const fs=require('node:fs'),path=require('node:path');
const {manifest,root,short}=require('./mysql-native-schema-build.cjs');
const {Compiler}=require('./mysql-procedural-port.cjs');
const {context,bindRecord}=require('./mysql-query-port.cjs');
const {q,str,kind,Parser,expression}=require('./mysql-expression-port.cjs');
const completed=[],remaining=[],sql=[],deferredSql=[],queueTriggers=[];
const bindings=[];
for(const trigger of manifest.triggers)for(const event of trigger.events)bindings.push({...trigger,event});
bindings.sort((a,b)=>a.name.localeCompare(b.name));
function rowContext(table,event,deferred) {
    const result=context();
    for(const alias of ['NEW','OLD']) {
        if(event==='INSERT'&&alias==='OLD'||event==='DELETE'&&alias==='NEW'){
            result.columns[alias]={pgType:'jsonb'};result.identifierSql[alias]='NULL';
            for(const column of table.columns){result.columns[alias+'.'+column.name]=column;result.identifierSql[alias+'.'+column.name]='NULL';}
            continue;
        }
        if(deferred)bindRecord(result,alias,table.columns);
        else {
            result.records[alias]=table.columns;
            for(const column of table.columns) {
                result.columns[alias+'.'+column.name]=column;
                result.identifierSql[alias+'.'+column.name]=alias+'.'+q(column.name);
            }
            result.columns[alias]={pgType:'jsonb'};
            const record=new Parser('',result).call('to_jsonb',[{identifier:alias,sql:alias,type:'json'}]);
            result.identifierSql[alias]=record.sql;
        }
    }
    return result;
}
for(const binding of bindings) {
    const id=short(binding.name+'_'+binding.event.toLowerCase());
    try {
        const routine=manifest.functions.find(f=>f.name===binding.routine);
        const options=rowContext(manifest.tables[binding.table],binding.event,binding.deferred);
        options.constants={TG_OP:binding.event,TG_TABLE_NAME:binding.table};
        if(binding.args)throw Error('Trigger arguments require explicit handling');
        const body=new Compiler(routine,{context:options,label:'guard_body'}).compile();
        if(binding.deferred) {
            deferredSql.push('CREATE PROCEDURE '+q(id)+'(IN `NEW` JSON, IN `OLD` JSON)\n'+body+'$$');
            const nativeOptions=rowContext(manifest.tables[binding.table],binding.event,false);
            const record=alias=>nativeOptions.records[alias]?nativeOptions.identifierSql[alias]:'NULL';
            queueTriggers.push('CREATE TRIGGER '+q(id)+' AFTER '+binding.event+' ON '+q(binding.table)+' FOR EACH ROW\nBEGIN\nINSERT INTO app_deferred_contract_checks (transaction_id,connection_id,contract_name,new_record,old_record) VALUES (app_transaction_id(),CONNECTION_ID(),'+str(id)+','+record('NEW')+','+record('OLD')+');\nEND$$');
        } else {
            sql.push('CREATE TRIGGER '+q(id)+' '+binding.timing+' '+binding.event+' ON '+q(binding.table)+' FOR EACH ROW\n'+body+'$$');
        }
        completed.push({...binding,nativeName:id});
    } catch(error) {remaining.push({...binding,reason:error.message});}
}
fs.writeFileSync(path.join(root,'database/schema/mysql-immediate-triggers.sql'),'DELIMITER $$\n'+sql.join('\n\n')+'\nDELIMITER ;\n');
fs.writeFileSync(path.join(root,'database/schema/mysql-deferred-procedures.sql'),'DELIMITER $$\n'+deferredSql.join('\n\n')+'\nDELIMITER ;\n');
const dispatch=completed.filter(b=>b.deferred).map(b=>'WHEN '+str(b.nativeName)+' THEN CALL '+q(b.nativeName)+'(new_value,old_value);').join('\n');
const validate='CREATE PROCEDURE app_validate_transaction()\nvalidation_body: BEGIN\nDECLARE pending_id BIGINT UNSIGNED;\nDECLARE contract_value VARCHAR(64);\nDECLARE new_value JSON;\nDECLARE old_value JSON;\nDECLARE finished BOOLEAN DEFAULT FALSE;\nDECLARE CONTINUE HANDLER FOR NOT FOUND SET finished=TRUE;\nvalidation_loop: LOOP\nSET finished=FALSE;\nSELECT id,contract_name,new_record,old_record INTO pending_id,contract_value,new_value,old_value FROM app_deferred_contract_checks WHERE transaction_id=app_transaction_id() AND connection_id=CONNECTION_ID() ORDER BY id LIMIT 1 FOR UPDATE;\nIF finished THEN LEAVE validation_loop; END IF;\nCASE contract_value\n'+dispatch+"\nELSE SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Unknown deferred content contract';\nEND CASE;\nDELETE FROM app_deferred_contract_checks WHERE id=pending_id;\nEND LOOP;\nEND$$";
fs.writeFileSync(path.join(root,'database/schema/mysql-deferred-triggers.sql'),'DELIMITER $$\n'+queueTriggers.join('\n\n')+'\n'+validate+'\nDELIMITER ;\n');
const rowChecks=require('./mysql-native-row-checks.json');
const checkSql=[];
for(const [table,checks] of Object.entries(rowChecks))if(checks.length)for(const event of ['INSERT','UPDATE']) {
    const statements=checks.map(c=>'IF ('+c.expression+") IS FALSE THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT="+str(('Constraint '+c.name).slice(0,128))+'; END IF;');
    checkSql.push('CREATE TRIGGER '+q(short(table+'_checks_'+event.toLowerCase()))+' BEFORE '+event+' ON '+q(table)+' FOR EACH ROW\nBEGIN\n'+statements.join('\n')+'\nEND$$');
}
fs.writeFileSync(path.join(root,'database/schema/mysql-row-checks.sql'),'DELIMITER $$\n'+checkSql.join('\n\n')+'\nDELIMITER ;\n');
const normalizers=[];
for(const table of Object.values(manifest.tables)) {
    const uuids=table.columns.filter(c=>c.pgType==='uuid');
    const geography=table.columns.filter(c=>c.pgType.startsWith('public.geography'));
    const derived=table.columns.filter(c=>c.definition.includes('GENERATED ALWAYS AS')&&!c.pgType.startsWith('public.geography'));
    if(!uuids.length&&!geography.length&&!derived.length)continue;
    const assignments=uuids.map(c=>'SET NEW.'+q(c.name)+'=app_uuid(NEW.'+q(c.name)+');');
    for(const c of derived) {
        const match=/GENERATED ALWAYS AS \(([\s\S]*)\) STORED$/.exec(c.definition);
        if(!match)throw Error('Unsupported generated column '+c.name);
        assignments.push('SET NEW.'+q(c.name)+'='+expression(match[1],{columns:Object.fromEntries(table.columns.map(c=>[c.name,c])),prefix:'NEW'}).sql+';');
    }
    for(const c of geography) {
        if(!c.definition.includes('GENERATED ALWAYS AS'))throw Error('Unexpected writable geography column');
        for(const coordinate of ['latitude','longitude'])assignments.push('IF NEW.'+q(coordinate)+' NOT BETWEEN -'+(coordinate==='latitude'?90:180)+' AND '+(coordinate==='latitude'?90:180)+" THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT="+str('Constraint '+table.name+'_'+coordinate+'_bounds')+'; END IF;');
        assignments.push('SET NEW.'+q(c.name)+"=IF(NEW.latitude IS NULL OR NEW.longitude IS NULL,NULL,ST_GeomFromText(CONCAT('POINT(',IF(NEW.longitude=-180,180,NEW.longitude),' ',NEW.latitude,')'),4326,'axis-order=long-lat'));");
    }
    for(const event of ['INSERT','UPDATE'])normalizers.push('CREATE TRIGGER '+q(short(table.name+'_types_'+event.toLowerCase()))+' BEFORE '+event+' ON '+q(table.name)+' FOR EACH ROW\nBEGIN\n'+assignments.join('\n')+'\nEND$$');
}
fs.writeFileSync(path.join(root,'database/schema/mysql-type-normalizers.sql'),'DELIMITER $$\n'+normalizers.join('\n\n')+'\nDELIMITER ;\n');
fs.writeFileSync(path.join(__dirname,'mysql-trigger-port-status.json'),JSON.stringify({completed,remaining},null,2));
console.log(JSON.stringify({completed:completed.length,remaining:remaining.length,errors:[...new Set(remaining.map(x=>x.routine+': '+x.reason))]},null,2));
