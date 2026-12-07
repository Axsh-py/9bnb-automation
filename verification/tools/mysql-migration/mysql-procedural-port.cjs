const {tokenize,expression,Parser,kind,q,str}=require('./mysql-expression-port.cjs');
const {compile,context,topSplit,bindRecord}=require('./mysql-query-port.cjs');
const {manifest,split,type,short}=require('./mysql-native-schema-build.cjs');
class Statements {
    constructor(body){this.tokens=tokenize(body);this.i=0;}
    peek(n=0){return(this.tokens[this.i+n]||'').toUpperCase();}
    take(){return this.tokens[this.i++];}
    eat(word){if(this.peek()===word){this.i++;return true;}return false;}
    need(word){if(!this.eat(word))throw Error('Expected '+word+' near '+this.tokens.slice(this.i,this.i+10).join(' '));}
    until(stops){let depth=0,cases=0,start=this.i;while(this.i<this.tokens.length){const t=this.peek();if(depth===0&&cases===0&&stops.includes(t))break;if(t==='('||t==='[')depth++;if(t===')'||t===']')depth--;if(t==='CASE')cases++;if(t==='END'&&cases>0)cases--;this.i++;}if(this.i===this.tokens.length&&stops.includes(';'))throw Error('Unterminated statement');return this.tokens.slice(start,this.i);}
    parse(){
        const declarations=[];
        if(this.eat('DECLARE'))while(this.peek()!=='BEGIN'){declarations.push(this.until([';']));this.need(';');}
        this.need('BEGIN');const body=this.block(['END','EXCEPTION']);let exception=[];
        if(this.eat('EXCEPTION')){this.need('WHEN');this.need('OTHERS');this.need('THEN');exception=this.block(['END']);}
        this.need('END');this.eat(';');if(this.i!==this.tokens.length)throw Error('Trailing procedural tokens');return{declarations,body,exception};
    }
    block(stops){const result=[];while(this.i<this.tokens.length&&!stops.includes(this.peek()))result.push(this.statement());return result;}
    statement(){
        const command=this.take().toUpperCase();
        if(command==='IF'){
            const branches=[];let condition=this.until(['THEN']);this.need('THEN');branches.push({condition,body:this.block(['ELSIF','ELSE','END'])});
            while(this.eat('ELSIF')){condition=this.until(['THEN']);this.need('THEN');branches.push({condition,body:this.block(['ELSIF','ELSE','END'])});}
            let otherwise=[];if(this.eat('ELSE'))otherwise=this.block(['END']);this.need('END');this.need('IF');this.need(';');return{command,branches,otherwise};
        }
        if(['WHILE','FOR','FOREACH'].includes(command)){
            const header=this.until(['LOOP']);this.need('LOOP');const body=this.block(['END']);this.need('END');this.need('LOOP');this.need(';');return{command,header,body};
        }
        if(command==='BEGIN'){const body=this.block(['END']);this.need('END');this.need(';');return{command,body};}
        const tail=this.until([';']);this.need(';');
        if(['RETURN','RAISE','SELECT','WITH','PERFORM','UPDATE','INSERT','DELETE','CONTINUE','EXIT'].includes(command))return{command,tokens:tail};
        const assignment=[this.tokens[this.i-tail.length-2],...tail];const at=assignment.indexOf(':=');
        if(at>=0)return{command:'ASSIGN',target:assignment.slice(0,at),value:assignment.slice(at+1)};
        throw Error('Unsupported statement '+command+' '+tail.join(' '));
    }
}
function parse(body){return new Statements(body).parse();}
function nativeType(pg) {
    pg=pg.replace(/\s*\.\s*/g,'.').replace(/\s*%\s*ROWTYPE/i,'').replace(/\s*\[\s*\]/g,'[]').trim();
    if(pg==='record'||pg.endsWith('[]')||manifest.tables[pg.replace(/^public\./,'')])return 'JSON';
    if(pg==='timestamptz')return 'DATETIME(6)';
    return type(pg);
}
class Compiler {
    constructor(routine,options={}) {
        this.routine=routine;this.settings=options;this.options=context(options.context||{});this.locals=new Map();this.serial=0;
        this.label=options.label||'routine_body';this.trigger=routine.returns==='trigger';this.tableResult=routine.returns.startsWith('TABLE(');
        for(const parameter of split(routine.args).filter(Boolean)) {
            const m=/^(\w+) ([\s\S]+?)(?: DEFAULT [\s\S]+)?$/.exec(parameter);
            if(!m)throw Error('Invalid parameter '+parameter);
            this.declare(m[1],m[2]);
        }
        this.options.columns._found={pgType:'boolean'};
        this.options.identifierSql.FOUND='`_found`';this.options.columns.FOUND={pgType:'boolean'};
    }
    declare(name,pgType) {
        pgType=pgType.replace(/\s*\.\s*/g,'.').replace(/\s*%\s*ROWTYPE/i,'').replace(/\s*\[\s*\]/g,'[]').trim();
        const record=manifest.tables[pgType.replace(/^public\./,'')];
        this.locals.set(name,{pgType,record:record?.columns,dynamic:pgType==='record',nativeType:nativeType(pgType)});
        this.options.columns[name]={pgType:record?'jsonb':pgType};
        if(record)bindRecord(this.options,name,record.columns);
    }
    expr(tokens){return expression(Array.isArray(tokens)?tokens.join(' '):tokens,this.options);}
    compile() {
        const tree=parse(this.routine.body);const declarations=[],initializers=[];
        for(const tokens of tree.declarations) {
            const name=tokens[0];let at=tokens.indexOf(':=');if(at<0)at=tokens.indexOf('DEFAULT');
            const pgType=tokens.slice(1,at<0?undefined:at).join(' ');this.declare(name,pgType);
            declarations.push('DECLARE '+q(name)+' '+this.locals.get(name).nativeType+';');
            if(at>=0)initializers.push('SET '+q(name)+' = '+this.expr(tokens.slice(at+1)).sql+';');
        }
        if(this.tableResult) {
            this.resultColumns=split(this.routine.returns.slice(6,-1)).map(value=>{const at=value.indexOf(' ');return{name:value.slice(0,at),pgType:value.slice(at+1)};});
            for(const c of this.resultColumns){this.declare(c.name,c.pgType);declarations.push('DECLARE '+q(c.name)+' '+nativeType(c.pgType)+';');}
            declarations.push('DECLARE `_rows` JSON;');initializers.unshift('SET `_rows` = JSON_ARRAY();');
        }
        declarations.push('DECLARE `_found` BOOLEAN DEFAULT FALSE;','DECLARE `_discard` LONGTEXT;');
        if(tree.exception.length)declarations.push('DECLARE EXIT HANDLER FOR SQLEXCEPTION\nBEGIN\n'+this.block(tree.exception).sql+'\nEND;');
        const body=this.block(tree.body).sql;
        return this.label+': BEGIN\n'+declarations.join('\n')+'\n'+initializers.join('\n')+'\n'+body+(this.tableResult?'\nRETURN `_rows`;':'')+'\nEND';
    }
    block(statements) {
        const output=[];let terminates=false;
        for(const statement of statements){const result=this.statement(statement);output.push(result.sql);if(result.terminates){terminates=true;break;}}
        return{sql:output.filter(Boolean).join('\n'),terminates};
    }
    statement(statement) {
        const n=statement.command;
        if(n==='IF') {
            const branches=[];let fallback=statement.otherwise;
            for(const branch of statement.branches){const condition=this.expr(branch.condition);if(Object.hasOwn(condition,'constant')){if(!condition.constant)continue;fallback=branch.body;break;}branches.push({condition,body:branch.body});}
            if(!branches.length)return this.block(fallback);
            const rendered=branches.map(branch=>({...branch,result:this.block(branch.body)}));const otherwise=this.block(fallback);
            return{sql:rendered.map((branch,i)=>(i?'ELSEIF ':'IF ')+branch.condition.sql+' THEN\n'+branch.result.sql).join('\n')+(otherwise.sql?'\nELSE\n'+otherwise.sql:'')+'\nEND IF;',terminates:fallback.length>0&&otherwise.terminates&&rendered.every(b=>b.result.terminates)};
        }
        if(n==='BEGIN'){const result=this.block(statement.body);return{...result,sql:'BEGIN\n'+result.sql+'\nEND;'};}
        if(n==='RAISE') {
            if(statement.tokens[0]?.toUpperCase()!=='EXCEPTION')throw Error('Non-error RAISE needs explicit port');
            const parts=topSplit(statement.tokens.slice(1)).map(p=>this.expr(p));
            if(parts.length!==1)throw Error('Formatted exception needs explicit port');
            return{sql:'SIGNAL SQLSTATE \'45000\' SET MESSAGE_TEXT = '+(parts[0].literal!==undefined?str(parts[0].literal.slice(0,128)):'LEFT('+parts[0].sql+',128)')+';',terminates:true};
        }
        if(n==='RETURN') {
            if(this.trigger)return{sql:'LEAVE '+this.label+';',terminates:true};
            if(statement.tokens[0]?.toUpperCase()==='NEXT') {
                const values=this.resultColumns.flatMap(c=>[{sql:str(c.name),type:'text'},{sql:q(c.name),type:kind(c.pgType),pgType:c.pgType}]);
                const record=new Parser('',this.options).call('jsonb_build_object',values).sql;
                return{sql:'SET `_rows` = JSON_ARRAY_APPEND(`_rows`,\'$\','+record+');'};
            }
            return{sql:'RETURN '+this.expr(statement.tokens).sql+';',terminates:true};
        }
        if(n==='ASSIGN') {
            const target=statement.target.join('').replaceAll('"','');const value=this.expr(statement.value);
            if(target.includes('.')&&!/^(NEW|OLD)\./i.test(target)) {
                const [record,field]=target.split('.');if(!this.locals.has(record))throw Error('Unknown record assignment '+target);
                return{sql:'SET '+q(record)+' = JSON_SET('+q(record)+', '+str('$."'+field+'"')+', '+new Parser('',this.options).jsonValue(value)+');'};
            }
            return{sql:'SET '+target.split('.').map(q).join('.')+' = '+value.sql+';'};
        }
        if(n==='SELECT'||n==='WITH')return{sql:this.select([n,...statement.tokens])};
        if(n==='PERFORM') {
            if(statement.tokens[0]?.toLowerCase()==='pg_advisory_xact_lock')return{sql:'SET `_discard` = '+this.expr(statement.tokens).sql+';'};
            return{sql:this.select(['SELECT',...statement.tokens],['_discard'],false)};
        }
        if(n==='WHILE')return{sql:'WHILE '+this.expr(statement.header).sql+' DO\n'+this.block(statement.body).sql+'\nEND WHILE;'};
        if(n==='FOREACH') {
            const name=statement.header[0];if(statement.header[1]?.toUpperCase()!=='IN'||statement.header[2]?.toUpperCase()!=='ARRAY')throw Error('FOREACH syntax needs explicit port');
            const array=this.expr(statement.header.slice(3));const suffix=++this.serial;const list='_array_'+suffix,index='_index_'+suffix;
            const local=this.locals.get(name);if(!local)throw Error('Undeclared foreach variable '+name);
            const item='app_json_get('+q(list)+', CAST('+q(index)+' AS CHAR))';
            const value=kind(local.pgType)==='json'?item:'app_json_scalar_text('+item+')';
            return{sql:'BEGIN\nDECLARE '+q(list)+' JSON;\nDECLARE '+q(index)+' INT DEFAULT 0;\nSET '+q(list)+' = '+array.sql+';\nWHILE '+q(index)+' < JSON_LENGTH('+q(list)+') DO\nSET '+q(name)+' = '+value+';\n'+this.block(statement.body).sql+'\nSET '+q(index)+' = '+q(index)+' + 1;\nEND WHILE;\nEND;'};
        }
        if(n==='FOR')return{sql:this.loop(statement)};
        if(n==='UPDATE')return{sql:this.update(statement.tokens)};
        if(n==='INSERT'||n==='DELETE')throw Error('Mutation needs explicit port: '+n+' '+statement.tokens.slice(0,10).join(' '));
        throw Error('Statement needs explicit port: '+n);
    }
    select(tokens,explicitTargets=null,strict=false) {
        let depth=0,into=-1;
        for(let i=0;i<tokens.length;i++){if(tokens[i]==='(')depth++;if(tokens[i]===')')depth--;if(depth===0&&tokens[i].toUpperCase()==='INTO'){into=i;break;}}
        let targets=explicitTargets;
        if(into>=0) {
            let end=into+1;if(tokens[end]?.toUpperCase()==='STRICT'){strict=true;end++;}
            const start=end;while(end<tokens.length&&!['FROM','WHERE','ORDER','GROUP','LIMIT','FOR'].includes(tokens[end].toUpperCase()))end++;
            targets=topSplit(tokens.slice(start,end)).map(t=>t.join(''));tokens=[...tokens.slice(0,into),...tokens.slice(end)];
        }
        if(!targets)throw Error('A SELECT statement has no target');
        const descriptor=targets.length===1?this.locals.get(targets[0]):null;
        const record=!!descriptor?.record||descriptor?.dynamic;
        const query=compile(tokens.join(' '),this.options,{record,into:targets,first:!strict});
        if(record&&descriptor.dynamic){bindRecord(this.options,targets[0],query.columns.map(c=>({...c,pgType:c.pgType||(c.type==='json'?'jsonb':c.type==='number'?'bigint':c.type==='boolean'?'boolean':'text')})));descriptor.record=this.options.records[targets[0]];}
        // SELECT may read the previous target value. Clear it only when no row was found.
        return 'BEGIN\nDECLARE CONTINUE HANDLER FOR NOT FOUND\nBEGIN\nSET `_found` = FALSE;\n'+targets.map(t=>'SET '+q(t)+' = NULL;').join('\n')+'\nEND;\nSET `_found` = TRUE;\n'+query.sql+';\n'+(strict?"IF NOT `_found` THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Required parent row is missing'; END IF;\n":'')+'END;';
    }
    loop(statement) {
        const inAt=statement.header.findIndex(t=>t.toUpperCase()==='IN');if(inAt<1)throw Error('FOR syntax needs explicit port');
        const names=topSplit(statement.header.slice(0,inAt)).map(t=>t.join(''));const name=names[0];const input=statement.header.slice(inAt+1);const range=input.indexOf('..');const suffix=++this.serial;
        if(range>=0) {
            const start=this.expr(input.slice(0,range)),end=this.expr(input.slice(range+1));const finish='_last_'+suffix;
            this.options.columns[name]={pgType:'integer'};
            return 'BEGIN\nDECLARE '+q(name)+' INT;\nDECLARE '+q(finish)+' INT;\nSET '+q(name)+' = '+start.sql+';\nSET '+q(finish)+' = '+end.sql+';\nWHILE '+q(name)+' <= '+q(finish)+' DO\n'+this.block(statement.body).sql+'\nSET '+q(name)+' = '+q(name)+' + 1;\nEND WHILE;\nEND;';
        }
        const local=this.locals.get(name);if(!local)throw Error('Undeclared query-loop variable '+name);
        const record=names.length===1&&(local.dynamic||!!local.record);
        const query=compile(input.join(' '),this.options,{record});
        if(record){bindRecord(this.options,name,query.columns.map(c=>({...c,pgType:c.pgType||(c.type==='json'?'jsonb':c.type==='number'?'bigint':c.type==='boolean'?'boolean':'text')})));local.record=this.options.records[name];}
        const cursor='_cursor_'+suffix,finished='_finished_'+suffix,label='fetch_loop_'+suffix;
        return 'BEGIN\nDECLARE '+q(finished)+' BOOLEAN DEFAULT FALSE;\nDECLARE '+q(cursor)+' CURSOR FOR '+query.sql+';\nDECLARE CONTINUE HANDLER FOR NOT FOUND SET '+q(finished)+' = TRUE;\nOPEN '+q(cursor)+';\n'+label+': LOOP\nFETCH '+q(cursor)+' INTO '+names.map(q).join(', ')+';\nIF '+q(finished)+' THEN LEAVE '+label+'; END IF;\n'+this.block(statement.body).sql+'\nEND LOOP;\nCLOSE '+q(cursor)+';\nEND;';
    }
    update(tokens) {
        const name=tokens[0];if(tokens[1]?.toUpperCase()!=='SET')throw Error('UPDATE syntax needs explicit port');
        let depth=0,where=-1;for(let i=2;i<tokens.length;i++){if(tokens[i]==='(')depth++;if(tokens[i]===')')depth--;if(depth===0&&tokens[i].toUpperCase()==='WHERE'){where=i;break;}}
        const assignments=topSplit(tokens.slice(2,where<0?undefined:where)).map(t=>{const equals=t.indexOf('=');if(equals<0)throw Error('Invalid UPDATE assignment');return q(t.slice(0,equals).join(''))+' = '+this.expr(t.slice(equals+1)).sql;});
        return 'UPDATE '+q(name)+' SET '+assignments.join(', ')+(where>=0?' WHERE '+this.expr(tokens.slice(where+1)).sql:'')+';';
    }
}
module.exports={parse,Compiler,nativeType};
if(require.main===module){
    const success=[],failed=[];
    for(const f of manifest.functions.filter(f=>f.language==='plpgsql')){try{parse(f.body);success.push(f.name);}catch(e){failed.push({name:f.name,error:e.message});}}
    require('fs').writeFileSync(require('path').join(__dirname,'mysql-procedural-parse-status.json'),JSON.stringify({success,failed},null,2));
    console.log(JSON.stringify({parsed:success.length,failed},null,2));
}
