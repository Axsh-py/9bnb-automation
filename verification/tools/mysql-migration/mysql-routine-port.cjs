const fs=require('node:fs'),path=require('node:path');
const {manifest,split,type,quote,root}=require('./mysql-native-schema-build.cjs');
const {expression}=require('./mysql-expression-port.cjs');
const {compile,context,bindRecord}=require('./mysql-query-port.cjs');
const {Compiler,nativeType}=require('./mysql-procedural-port.cjs');
const completed=[],remaining=[],sql=[];
for(const routine of manifest.functions) {
    try {
        if(routine.returns==='trigger')throw Error('Trigger routine is installed through its table bindings');
        if(routine.name==='timely_same_event') {sql.push(fs.readFileSync(path.join(root,'database/schema/mysql-event-identity.sql'),'utf8'));completed.push(routine.name);continue;}
        if(routine.name==='seo_plan_due'&&split(routine.args).length===2)throw Error('Overload must be consolidated into the three-argument routine');
        const params=split(routine.args).filter(Boolean).map(p=>{const m=/^(\w+) ([\s\S]+?)(?: DEFAULT [\s\S]+)?$/.exec(p);if(!m)throw Error('Unsupported parameter '+p);const table=manifest.tables[m[2].replace(/^public\./,'')];return {name:m[1],pgType:m[2],record:table?.columns,mysqlType:nativeType(m[2])};});
        const body=routine.body.trim().replace(/;$/,'');
        const options=context({columns:Object.fromEntries(params.map(p=>[p.name,p]))});
        for(const param of params.filter(p=>p.record))bindRecord(options,param.name,param.record);
        let nativeBody;
        if(routine.language==='plpgsql')nativeBody=new Compiler(routine,{context:options}).compile();
        else {let result;try {if(!/^SELECT\s/i.test(body))throw Error('query');result=expression(body.replace(/^SELECT\s+/i,''),options);}catch {result={sql:'('+compile(body,options).sql+')'};}nativeBody='BEGIN\n    RETURN '+result.sql+';\nEND';}
        sql.push('CREATE FUNCTION '+quote(routine.name)+'('+params.map(p=>quote(p.name)+' '+p.mysqlType).join(', ')+') RETURNS '+(routine.returns.startsWith('TABLE(')?'JSON':nativeType(routine.returns))+' NOT DETERMINISTIC READS SQL DATA\n'+nativeBody+'$$');
        completed.push(routine.name);
    } catch(error) {remaining.push({name:routine.name,args:routine.args,reason:error.message});}
}
fs.writeFileSync(path.join(root,'database/schema/mysql-expression-functions.sql'),'-- Native expression routines. Other routines and transaction contracts are installed separately.\nDELIMITER $$\n'+sql.join('\n\n')+'\nDELIMITER ;\n');
fs.writeFileSync(path.join(__dirname,'mysql-routine-port-status.json'),JSON.stringify({completed,remaining},null,2));
console.log(JSON.stringify({completed:completed.length,remaining:remaining.length,names:completed},null,2));
