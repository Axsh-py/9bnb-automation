const {expression,Parser,tokenize,kind,str,q}=require('./mysql-expression-port.cjs');
const manifest=require('./mysql-contract-source.json');
const clean=s=>s.replaceAll('"','');
function topSplit(tokens,separator=',') {
    let depth=0,caseDepth=0,start=0;const parts=[];
    for(let i=0;i<tokens.length;i++){
        const t=tokens[i].toUpperCase();if(t==='('||t==='[')depth++;if(t===')'||t===']')depth--;
        if(depth===0&&t==='CASE')caseDepth++;if(depth===0&&t==='END')caseDepth--;
        if(depth===0&&caseDepth===0&&t===separator){parts.push(tokens.slice(start,i));start=i+1;}
    }
    parts.push(tokens.slice(start));return parts;
}
function group(state) {
    if(state.tokens[state.i++]!=='(')throw Error('Expected a query group');let depth=1,start=state.i;
    while(state.i<state.tokens.length&&depth>0){const t=state.tokens[state.i++];if(t==='(')depth++;if(t===')')depth--;}
    if(depth!==0)throw Error('Unclosed query group');return state.tokens.slice(start,state.i-1);
}
function context(options={}) {
    return {...options,columns:{...options.columns},records:{...options.records},identifierSql:{...options.identifierSql},ctes:{...options.ctes},sourceAliases:[],noMergeAliases:[],query:compile,order,window:windowSpec};
}
function ex(tokens,options){return expression(Array.isArray(tokens)?tokens.join(' '):tokens,options);}
function order(sql,options) {
    return topSplit(tokenize(sql)).map(t=>{
        let nulls;let direction='ASC';
        if(t.at(-2)?.toUpperCase()==='NULLS'){nulls=t.pop().toUpperCase();t.pop();}
        if(['ASC','DESC'].includes(t.at(-1)?.toUpperCase()))direction=t.pop().toUpperCase();
        nulls??=direction==='ASC'?'LAST':'FIRST';const value=ex(t,options).sql;
        return '('+value+' IS NULL) '+(nulls==='LAST'?'ASC':'DESC')+', '+value+' '+direction;
    }).join(', ');
}
function windowSpec(sql,options) {
    const tokens=tokenize(sql);let part=[],sort=[],target=part;
    for(let i=0;i<tokens.length;i++){
        if(tokens[i].toUpperCase()==='PARTITION'&&tokens[i+1]?.toUpperCase()==='BY'){i++;continue;}
        if(tokens[i].toUpperCase()==='ORDER'&&tokens[i+1]?.toUpperCase()==='BY'){target=sort;i++;continue;}
        target.push(tokens[i]);
    }
    return (part.length?'PARTITION BY '+topSplit(part).map(t=>ex(t,options).sql).join(', '):'')+(sort.length?' ORDER BY '+order(sort.join(' '),options):'');
}
function bind(options,alias,columns,scalar=false) {
    options.records[alias]=columns;
    options.sourceAliases.push(alias);
    for(const c of columns){options.columns[alias+'.'+c.name]=c;options.columns[c.name]=c;options.identifierSql[alias+'.'+c.name]=q(alias)+'.'+q(c.name);options.identifierSql[c.name]=q(alias)+'.'+q(c.name);}
    if(scalar && columns.length){options.identifierSql[alias]=q(alias)+'.'+q(columns[0].name);options.columns[alias]=columns[0];}
}
const joinWords=new Set(['JOIN','INNER','LEFT','RIGHT','CROSS','FULL','OUTER','ON','USING']);
function sources(tokens,options) {
    const state={tokens,i:0};const out=[];
    while(state.i<tokens.length) {
        const t=tokens[state.i].toUpperCase();
        if(t===','||joinWords.has(t)&&t!=='ON'&&t!=='USING'){out.push(tokens[state.i++]);continue;}
        if(t==='ON') {
            state.i++;const start=state.i;let depth=0;
            while(state.i<tokens.length){const a=tokens[state.i].toUpperCase();if(depth===0&&(a===','||joinWords.has(a)))break;if(a==='(')depth++;if(a===')')depth--;state.i++;}
            out.push('ON '+ex(tokens.slice(start,state.i),options).sql);continue;
        }
        if(t==='USING'){state.i++;out.push('USING ('+group(state).map(x=>x===','?x:q(clean(x))).join(' ')+')');continue;}
        let lateral=false;if(t==='LATERAL'){lateral=true;state.i++;}
        let name=null,sql=null,columns=[],scalar=false,jsonSource=null;
        if(tokens[state.i]==='(') {
            const inner=group(state);
            if(['SELECT','WITH'].includes(inner[0]?.toUpperCase())){const sub=compile(inner.join(' '),options);sql='('+sub.sql+')';columns=sub.columns;}
            else if(inner[0]?.toUpperCase()==='VALUES'){
                const rows=topSplit(inner.slice(1)).map(r=>{if(r[0]!=='('||r.at(-1)!==')')throw Error('Invalid VALUES row');return topSplit(r.slice(1,-1)).map(x=>ex(x,options));});
                columns=rows[0].map((v,i)=>({name:'column'+i,type:v.type}));
                sql='('+rows.map((r,i)=>'SELECT '+r.map((v,j)=>v.sql+(i===0?' AS '+q(columns[j].name):'')).join(', ')).join(' UNION ALL ')+')';
            } else {sql='('+sources(inner,options)+')';}
        } else {
            name=clean(tokens[state.i++]);
            if(tokens[state.i]==='.') {state.i++;name=clean(tokens[state.i++]);}
            if(tokens[state.i]==='(') {
                const args=topSplit(group(state)).map(a=>ex(a,options));
                const text=name==='jsonb_array_elements_text'||name==='unnest'||name==='regexp_split_to_table'||name==='jsonb_object_keys';
                let doc=args[0]?.sql;
                if(name==='jsonb_object_keys')doc='JSON_KEYS('+doc+')';
                if(name==='jsonb_each')doc='app_json_pairs('+doc+')';
                if(name==='regexp_split_to_table')doc='app_regex_split('+args.map(x=>x.sql).join(', ')+')';
                if(name==='generate_series')doc='app_integer_series('+args.map(x=>x.sql).join(', ')+')';
                if(name==='seo_plan_fields')doc='seo_plan_fields('+doc+')';
                if(!['jsonb_array_elements','jsonb_array_elements_text','jsonb_object_keys','jsonb_each','unnest','regexp_split_to_table','jsonb_to_recordset','generate_series','seo_plan_fields'].includes(name))throw Error('Unsupported table function '+name);
                let ordinality=false;
                if(tokens[state.i]?.toUpperCase()==='WITH'&&tokens[state.i+1]?.toUpperCase()==='ORDINALITY'){ordinality=true;state.i+=2;}
                columns=[{name:'value',pgType:text?'text':name==='generate_series'?'integer':'jsonb',type:text?'text':name==='generate_series'?'number':'json'}];
                if(ordinality)columns.push({name:'ordinality',pgType:'integer',type:'number'});
                jsonSource={name,args,doc,text,ordinality};scalar=true;lateral=false;
            } else {
                if(name==='pg_timezone_names'){name='app_time_zones';columns=[{name:'name',pgType:'text'}];}
                else columns=manifest.tables[name]?.columns || options.ctes[name];
                if(!columns)throw Error('Unknown table or CTE '+name);
                sql=q(name);
            }
        }
        if(tokens[state.i]?.toUpperCase()==='AS')state.i++;
        let alias=name;
        if(state.i<tokens.length&&!joinWords.has(tokens[state.i].toUpperCase())&&tokens[state.i]!==',')alias=clean(tokens[state.i++]);
        if(!alias&&sql){out.push(sql);continue;}
        if(!alias)throw Error('A derived source needs an alias');
        // MySQL 8 can lose correlated JSON_TABLE column bindings when merging a CTE.
        if(name && options.ctes[name])options.noMergeAliases.push(alias);
        const renamed=tokens[state.i]==='('?topSplit(group(state)):null;
        if(jsonSource?.name==='jsonb_each') {
            columns=[{name:'key',pgType:'text'},{name:'value',pgType:'jsonb'}];scalar=false;
        } else if(jsonSource?.name==='jsonb_to_recordset') {
            if(!renamed)throw Error('Recordset lacks columns');
            columns=renamed.map(p=>{const col=clean(p.shift()),type=p.join(' ').toLowerCase();return{name:col,pgType:type,type:kind(type)};});
        } else if(jsonSource?.name==='seo_plan_fields') {
            columns=[{name:'path',pgType:'text'},{name:'kind',pgType:'text'},{name:'ordinal',pgType:'integer'},{name:'parent_position',pgType:'integer'},{name:'node',pgType:'jsonb'}];scalar=false;
        } else if(renamed) {
            if(renamed.length!==columns.length)throw Error('Derived column rename mismatch');
            if(!jsonSource)sql='(SELECT '+columns.map((c,i)=>q('_derived')+'.'+q(c.name)+' AS '+q(clean(renamed[i].join(' ')))).join(', ')+' FROM '+sql+' AS '+q('_derived')+')';
            columns=columns.map((c,i)=>({...c,name:clean(renamed[i].join(' '))}));
        }
        if(jsonSource) {
            const defs=columns.map((c,i)=>{
                if(jsonSource.ordinality&&i===1)return q(c.name)+' FOR ORDINALITY';
                const native=c.pgType==='jsonb'?'JSON':/int/.test(c.pgType)?'BIGINT':'LONGTEXT';
                const jsonPath=['jsonb_to_recordset','seo_plan_fields','jsonb_each'].includes(jsonSource.name)?'$."'+c.name+'"':'$';
                return q(c.name)+' '+native+' PATH '+str(jsonPath)+' NULL ON EMPTY ERROR ON ERROR';
            });
            sql='JSON_TABLE('+jsonSource.doc+", '$[*]' COLUMNS ("+defs.join(', ')+'))';
        }
        bind(options,alias,columns,scalar);
        if(jsonSource?.name==='jsonb_to_recordset') {
            for(const c of columns.filter(c=>/timestamp/.test(c.pgType))) {
                const value='app_timestamp('+q(alias)+'.'+q(c.name)+')';
                options.identifierSql[alias+'.'+c.name]=value;
                options.identifierSql[c.name]=value;
            }
        }
        out.push((lateral?'LATERAL ':'')+sql+' AS '+q(alias));
    }
    return out.join(' ');
}
function compile(sql,initial={},transform={}) {
    if(/^SELECT\s+(jsonb_array_elements_text|jsonb_array_elements|unnest)\s*\([\s\S]+\)$/i.test(sql.trim())&&!/\bFROM\b/i.test(sql))return compile('SELECT value FROM '+sql.trim().replace(/^SELECT\s+/i,''),initial,transform);
    const options=context(initial);let tokens=tokenize(sql.trim().replace(/;$/,''));
    if(tokens[0]?.toUpperCase()==='WITH') {
        const state={tokens,i:1};const ctes=[];
        do {
            const name=clean(tokens[state.i++]);if(tokens[state.i++]?.toUpperCase()!=='AS')throw Error('CTE syntax requires explicit port');
            const result=compile(group(state).join(' '),options);options.ctes[name]=result.columns;ctes.push(q(name)+' AS ('+result.sql+')');
            if(tokens[state.i]!==',')break;state.i++;
        } while(state.i<tokens.length);
        const final=compile(tokens.slice(state.i).join(' '),options,transform);return {...final,sql:'WITH '+ctes.join(', ')+' '+final.sql};
    }
    const unions=topSplit(tokens,'UNION');
    if(unions.length>1){const queries=unions.map((t,i)=>{let all=false;if(i>0&&t[0]?.toUpperCase()==='ALL'){t=t.slice(1);all=true;}return{...compile(t.join(' '),options),all};});return{sql:queries.map((r,i)=>(i?'UNION '+(r.all?'ALL ':''):'')+r.sql).join(' '),columns:queries[0].columns};}
    if(tokens.shift()?.toUpperCase()!=='SELECT')throw Error('Expected SELECT query');
    let distinct=false,distinctOn=null;if(tokens[0]?.toUpperCase()==='DISTINCT'){tokens.shift();distinct=true;if(tokens[0]?.toUpperCase()==='ON'){tokens.shift();const state={tokens,i:0};distinctOn=group(state);tokens=tokens.slice(state.i);distinct=false;}}
    const bounds=[];let depth=0,caseDepth=0;
    for(let i=0;i<tokens.length;i++){
        const t=tokens[i].toUpperCase();if(t==='('||t==='[')depth++;if(t===')'||t===']')depth--;if(depth===0&&t==='CASE')caseDepth++;if(depth===0&&t==='END')caseDepth--;
        if(depth||caseDepth)continue;
        if(['FROM','WHERE','HAVING','LIMIT','OFFSET','INTO'].includes(t)&&tokens[i-1]?.toUpperCase()!=='DISTINCT')bounds.push({name:t,index:i,length:1});
        if(['ORDER','GROUP','FOR'].includes(t)&&['BY','UPDATE','SHARE'].includes(tokens[i+1]?.toUpperCase()))bounds.push({name:t,index:i,length:2});
    }
    const clauses={};for(let i=0;i<bounds.length;i++)clauses[bounds[i].name]=tokens.slice(bounds[i].index+bounds[i].length,bounds[i+1]?.index??tokens.length);
    if(clauses.INTO)throw Error('SELECT INTO requires procedural handling');
    let from=clauses.FROM?sources(clauses.FROM,options):'';
    const columns=[],projection=[];const selected=topSplit(tokens.slice(0,bounds[0]?.index??tokens.length)).map(t=>{
        const expand=alias=>{for(const c of options.records[alias]){columns.push(c);projection.push({name:c.name,sql:options.identifierSql[alias+'.'+c.name]||q(alias)+'.'+q(c.name),type:c.type||kind(c.pgType),pgType:c.pgType});}};
        if(t.length===1&&t[0]==='*'){for(const alias of options.sourceAliases)expand(alias);return '*';}
        if(t.length===3&&t[1]==='.'&&t[2]==='*'){const alias=clean(t[0]);const record=options.records[alias];if(!record)throw Error('Unknown row '+alias);expand(alias);return q(alias)+'.*';}
        const parser=new Parser(t.join(' '),options);const value=parser.expr(0);let alias;
        if(parser.eat('AS'))alias=clean(parser.take());else if(parser.i===parser.tokens.length-1)alias=clean(parser.take());
        if(parser.i!==parser.tokens.length)throw Error('Unconsumed SELECT expression '+parser.tokens.slice(parser.i).join(' '));
        alias??=value.identifier?.split('.').at(-1)||'value';columns.push({name:alias,type:value.type,pgType:value.pgType});
        projection.push({...value,name:alias});
        return value.sql+' AS '+q(alias);
    });
    const jsonResult=()=>new Parser('',options).call('jsonb_build_object',projection.flatMap(p=>[{sql:str(p.name),type:'text'},p])).sql;
    if(distinctOn) {
        if(transform.record||transform.into||clauses.GROUP||clauses.HAVING||clauses.LIMIT||clauses.OFFSET||clauses.FOR)throw Error('Complex DISTINCT ON requires explicit port');
        let inner='SELECT '+projection.map(p=>p.sql+' AS '+q(p.name)).join(', ')+', ROW_NUMBER() OVER (PARTITION BY '+topSplit(distinctOn).map(t=>ex(t,options).sql).join(', ')+(clauses.ORDER?' ORDER BY '+order(clauses.ORDER.join(' '),options):'')+') AS `_row_rank` FROM '+from;
        if(clauses.WHERE)inner+=' WHERE '+ex(clauses.WHERE,options).sql;
        let result='SELECT '+columns.map(c=>q('_ranked')+'.'+q(c.name)).join(', ')+' FROM ('+inner+') AS `_ranked` WHERE `_row_rank`=1';
        if(clauses.ORDER) {
            const sortOptions=context(options);
            for(const p of projection){if(p.identifier)sortOptions.identifierSql[p.identifier]=q('_ranked')+'.'+q(p.name);for(const alias of options.sourceAliases)sortOptions.identifierSql[alias+'.'+p.name]=q('_ranked')+'.'+q(p.name);sortOptions.identifierSql[p.name]=q('_ranked')+'.'+q(p.name);}
            result+=' ORDER BY '+order(clauses.ORDER.join(' '),sortOptions);
        }
        return {sql:result,columns};
    }
    const hints=options.noMergeAliases.length?'/*+ '+options.noMergeAliases.map(a=>'NO_MERGE('+q(a)+')').join(' ')+' */ ':'';
    let result='SELECT '+hints+(distinct?'DISTINCT ':'')+(transform.record?jsonResult():selected.join(', '))+(transform.into?' INTO '+transform.into.map(q).join(', '):'')+(from?' FROM '+from:'');
    if(clauses.WHERE)result+=' WHERE '+ex(clauses.WHERE,options).sql;
    if(clauses.GROUP)result+=' GROUP BY '+topSplit(clauses.GROUP).map(t=>ex(t,options).sql).join(', ');
    if(clauses.HAVING)result+=' HAVING '+ex(clauses.HAVING,options).sql;
    for(const c of columns)options.columns[c.name]=c;
    if(clauses.ORDER)result+=' ORDER BY '+order(clauses.ORDER.join(' '),options);
    if(clauses.LIMIT)result+=' LIMIT '+ex(clauses.LIMIT,options).sql;
    else if(transform.first)result+=' LIMIT 1';
    if(clauses.OFFSET)result+=' OFFSET '+ex(clauses.OFFSET,options).sql;
    if(clauses.FOR)result+=' FOR UPDATE';
    return {sql:result,columns};
}
function bindRecord(options,name,columns) {
    options.records[name]=columns;options.columns[name]={pgType:'jsonb'};
    for(const column of columns) {
        const value='app_json_get('+q(name)+', '+str(column.name)+')';
        let sql=column.pgType==='jsonb'?value:'app_json_scalar_text('+value+')';
        if(/^(bigint|integer|smallint)$/.test(column.pgType))sql='CAST('+sql+' AS SIGNED)';
        if(column.pgType==='boolean')sql='app_json_boolean('+value+')';
        if(/^numeric/.test(column.pgType))sql='CAST('+sql+' AS '+column.pgType.replace('numeric','DECIMAL')+')';
        if(column.pgType.startsWith('timestamp'))sql='app_timestamp('+sql+')';
        if(column.pgType==='date')sql='app_date('+sql+')';
        if(column.pgType.includes('geography'))sql='app_geography_from_text('+sql+')';
        options.identifierSql[name+'.'+column.name]=sql;options.columns[name+'.'+column.name]=column;
    }
}
module.exports={compile,context,topSplit,order,windowSpec,bindRecord};
