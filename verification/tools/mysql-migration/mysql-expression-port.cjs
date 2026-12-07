// Build-time expression conversion. Unsupported syntax throws; it is never silently discarded.
const manifest = require('./mysql-contract-source.json');
const known = new Map(manifest.functions.map(f => [f.name, f.returns]));
const compositeParameters=new Map(manifest.functions.map(f=>[f.name,f.args.split(',').map(p=>!!manifest.tables[p.trim().replace(/^\w+\s+/,'').replace(/^public\./,'')])]));
const q = s => '`' + s.replaceAll('`', '``') + '`';
const str = s => "'" + s.replaceAll("'", "''") + "'";
const kind = t => /geography/i.test(t || '') ? 'geometry' : /jsonb|\[\]/i.test(t || '') ? 'json' : /boolean/i.test(t || '') ? 'boolean' : /int|numeric|decimal|double|real/i.test(t || '') ? 'number' : /timestamp|date/i.test(t || '') ? 'date' : 'text';
function tokenize(s) {
    s=s.replace(/\bE'((?:''|\\.|[^'])*)'/g,(_,value)=>str(value.replaceAll("''", "'").replace(/\\([nrtbf\\'])/g,(_,c)=>({n:'\n',r:'\r',t:'\t',b:'\b',f:'\f',"\\":"\\","'":"'"}[c]))));
    s=s.replace(/\$(\w*)\$([\s\S]*?)\$\1\$/g,(_,tag,value)=>str(value));
    const result = [];
    const re = /\s+|--[^\n]*|\/\*[\s\S]*?\*\/|'(?:''|[^'])*'|"(?:""|[^"])*"|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|::|:=|\.\.|->>|->|#>>|#>|\?&|\?\||@>|<@|!~\*|!~|~\*|\|\||<=|>=|<>|!=|=>|[A-Za-z_][A-Za-z_0-9$]*|[();.,\[\]+\-*/%=<>~?]/gy;
    let i = 0;
    while (i < s.length) {
        re.lastIndex = i; const m = re.exec(s);
        if (!m) throw Error('Unrecognised token at ' + s.slice(i, i + 90));
        i = re.lastIndex;
        if (!/^\s|^--|^\/\*/.test(m[0])) result.push(m[0]);
    }
    return result;
}
class Parser {
    constructor(sql, options = {}) { this.tokens = tokenize(sql); this.i = 0; this.options = options; }
    peek(n = 0) { return (this.tokens[this.i + n] || '').toUpperCase(); }
    take() { return this.tokens[this.i++]; }
    eat(t) { if (this.peek() === t) { this.i++; return true; } return false; }
    need(t) { if (!this.eat(t)) throw Error('Expected ' + t + ', got ' + this.tokens.slice(this.i, this.i + 8).join(' ')); }
    node(sql, type = 'text', extra = {}) { return {sql, type, ...extra}; }
    parse() {
        const value = this.expr(0);
        if (this.i !== this.tokens.length) throw Error('Unconsumed expression: ' + this.tokens.slice(this.i).join(' '));
        return value;
    }
    list(close = ')') {
        const list = [];
        if (this.eat(close)) return list;
        do { list.push(this.expr(0)); } while (this.eat(','));
        this.need(close); return list;
    }
    atom() {
        const token = this.take();
        if (token === undefined) throw Error('Missing expression');
        const upper = token.toUpperCase();
        if (token === '(') {
            if(['SELECT','WITH'].includes(this.peek())) {
                if(!this.options.query)throw Error('Subquery requires a query-level port');
                let depth=1,start=this.i;
                while(this.i<this.tokens.length&&depth>0){const t=this.take();if(t==='(')depth++;if(t===')')depth--;}
                const result=this.options.query(this.tokens.slice(start,this.i-1).join(' '),this.options);
                return this.node('('+result.sql+')',result.columns?.[0]?.type||'text');
            }
            const values = this.list();
            if (values.length === 1) return {...values[0], sql: '(' + values[0].sql + ')'};
            return this.node('ROW(' + values.map(x=>x.sql).join(', ') + ')', 'row', {values});
        }
        if (['-', '+', 'NOT'].includes(upper)) { const x = this.expr(upper === 'NOT' ? 25 : 85); return this.node('(' + upper + ' ' + x.sql + ')', upper === 'NOT' ? 'boolean' : x.type,upper==='NOT'&&Object.hasOwn(x,'constant')?{constant:x.constant===null?null:!x.constant}:{}); }
        if(upper==='EXISTS'){const x=this.atom();return this.node('EXISTS '+x.sql,'boolean');}
        if(token==='*')return this.node('*','number');
        if(token==='?')return this.node('?','text');
        if (token[0] === "'") {const literal=token.slice(1,-1).replaceAll("''", "'");return this.node(token, 'text', {literal,constant:literal});}
        if (/^\d/.test(token)) return this.node(token, 'number',{constant:Number(token)});
        if (['TRUE','FALSE','NULL'].includes(upper)) return this.node(upper, upper === 'NULL' ? 'null' : 'boolean',{constant:upper==='NULL'?null:upper==='TRUE'});
        if (upper === 'ARRAY') { this.need('['); const values=this.list(']'); return this.node('JSON_ARRAY('+values.map(x=>x.sql).join(', ')+')','json',{values}); }
        if (upper === 'CASE') {
            const base=this.peek()==='WHEN'?null:this.expr(0); const parts=['CASE'+(base?' '+base.sql:'')]; let resultType;
            while(this.eat('WHEN')) { const condition=this.expr(0);this.need('THEN');const value=this.expr(0);if(value.type!=='null')resultType??=value;parts.push('WHEN '+condition.sql+' THEN '+value.sql); }
            if(this.eat('ELSE')){const value=this.expr(0);if(value.type!=='null')resultType??=value;parts.push('ELSE '+value.sql);}this.need('END');parts.push('END');return this.node('('+parts.join(' ')+')',resultType?.type||'text',{pgType:resultType?.pgType});
        }
        if (upper === 'INTERVAL') { const raw=this.take();const m=/^'([+-]?\d+)\s+(day|hour|minute|second|microsecond|week|month|year)s?'$/i.exec(raw);if(!m)throw Error('Unsupported interval '+raw);return this.node('INTERVAL '+m[1]+' '+m[2].toUpperCase(),'interval'); }
        let name=token.replaceAll('"','');
        while(this.eat('.'))name+='.'+this.take().replaceAll('"','');
        name=name.replace(/^public\./,'');
        if(Object.hasOwn(this.options.constants||{},name)){const value=this.options.constants[name];return this.node(str(value),'text',{constant:value,literal:value});}
        if(this.eat('(')) {
            if(name.toLowerCase()==='count'&&this.eat('DISTINCT')){const values=this.list();return this.node('COUNT(DISTINCT '+values.map(v=>v.sql).join(', ')+')','number');}
            if(name.toLowerCase()==='make_interval'){const unit=this.take().toLowerCase();this.need('=>');const value=this.expr(0);this.need(')');if(unit!=='secs')throw Error('Interval unit requires explicit port');return this.node('INTERVAL ('+value.sql+') SECOND','interval');}
            if(name.toLowerCase()==='substring') {
                const value=this.expr(0);
                if(this.eat('FROM')){const pattern=this.expr(0);this.need(')');if(pattern.literal!=='^https://([^/]+)')throw Error('Regex capture requires explicit port');return this.node('app_https_host('+value.sql+')','text');}
                const args=[value];while(this.eat(','))args.push(this.expr(0));this.need(')');return this.call(name,args);
            }
            if(name.toLowerCase()==='position') {const needle=this.expr(36);this.need('IN');const haystack=this.expr(0);this.need(')');return this.node('LOCATE('+needle.sql+', '+haystack.sql+')','number');}
            if(name.toLowerCase()==='extract') {const part=this.take();this.need('FROM');const value=this.expr(0);this.need(')');if(part.toUpperCase()!=='EPOCH')throw Error('Date extraction needs explicit port');return this.node('app_epoch('+value.sql+')','number');}
            if(name.toUpperCase()==='TRIM' && ['BOTH','LEADING','TRAILING'].includes(this.peek())) {
                const side=this.take();const chars=this.peek()==='FROM'?this.node("' '"):this.expr(0);this.need('FROM');const value=this.expr(0);this.need(')');return this.node('app_trim('+value.sql+', '+chars.sql+', '+str(side.toUpperCase())+')');
            }
            if(['jsonb_agg','string_agg'].includes(name.toLowerCase())) {
                const distinct=this.eat('DISTINCT');const value=this.expr(0);let separator=null;if(this.eat(','))separator=this.expr(0);
                let order='';
                if(this.eat('ORDER')){this.need('BY');const start=this.i;let depth=0;while(this.i<this.tokens.length){const t=this.tokens[this.i];if(t===')'&&depth===0)break;if(t==='(')depth++;if(t===')')depth--;this.i++;}if(!this.options.order)throw Error('Ordered aggregate requires query-level port');order=' ORDER BY '+this.options.order(this.tokens.slice(start,this.i).join(' '),this.options);}
                this.need(')');
                const textAggregate=name.toLowerCase()==='string_agg';
                const encoded=textAggregate?'IF('+value.sql+' IS NULL,NULL,'+this.jsonText(value)+')':this.jsonText(value);
                const actual='GROUP_CONCAT('+encoded+order+" SEPARATOR ',')";
                const count=textAggregate?'COUNT('+value.sql+')':'COUNT(*)';
                // Both byte length and element count are checked by the helper, so GROUP_CONCAT truncation fails closed.
                let result='app_json_array_aggregate('+actual+', '+count+', COALESCE(SUM(OCTET_LENGTH('+encoded+')),0) + GREATEST('+count+' - 1,0))';
                if(distinct)result='app_json_unique('+result+')';
                if(textAggregate)result='app_array_join('+result+', '+(separator?.sql||"','")+')';
                return this.node(result,textAggregate?'text':'json');
            }
            const value=this.call(name,this.list());
            if(this.eat('FILTER')){this.need('(');this.need('WHERE');const condition=this.expr(0);this.need(')');if(name.toLowerCase()!=='count')throw Error('Filtered aggregate requires explicit port');return this.node('COUNT(CASE WHEN '+condition.sql+' THEN 1 END)','number');}
            if(this.eat('OVER')){this.need('(');const start=this.i;let depth=0;while(this.i<this.tokens.length){const t=this.tokens[this.i];if(t===')'&&depth===0)break;if(t==='(')depth++;if(t===')')depth--;this.i++;}this.need(')');if(!this.options.window)throw Error('Window requires query-level port');return this.node(value.sql+' OVER ('+this.options.window(this.tokens.slice(start,this.i-1).join(' '),this.options)+')',value.type);}
            return value;
        }
        if (upper === 'CURRENT_TIMESTAMP')return this.node('UTC_TIMESTAMP(6)','date');
        const columns=this.options.columns || {};
        const definition=columns[name] || columns[name.split('.').at(-1)];
        const type=definition?.type||kind(typeof definition==='string'?definition:definition?.pgType);
        let sql=name.split('.').map(q).join('.');
        if(this.options.prefix && !name.includes('.') && columns[name])sql=this.options.prefix+'.'+q(name);
        if(this.options.identifierSql?.[name])sql=this.options.identifierSql[name];
        return this.node(sql,type,{identifier:name,pgType:typeof definition==='string'?definition:definition?.pgType});
    }
    cast(x) {
        let name=this.take().toLowerCase();
        if(name==='public'&&this.eat('.'))name=this.take().toLowerCase();
        if(name==='character'&&this.eat('VARYING'))name='varchar';
        if(name==='double'){this.need('PRECISION');name='double';}
        if(name==='timestamp'&&['WITH','WITHOUT'].includes(this.peek())){this.take();this.need('TIME');this.need('ZONE');}
        if(this.eat('(')){const params=this.list();name+='('+params.map(p=>p.sql).join(',')+')';}
        if(this.eat('[')){this.need(']');return {...x,type:'json'};}
        if(['text','varchar','character','name','uuid'].includes(name) || /^(varchar|character)\(/.test(name)) {
            if(x.type==='text'||x.type==='null')return x;
            return this.node(x.type==='json'?'app_json_text('+x.sql+')':'CAST('+x.sql+' AS CHAR)','text',x.literal!==undefined?{literal:x.literal}:{});
        }
        if(name==='jsonb') {
            if(x.literal==='{}')return this.node('JSON_OBJECT()','json');
            if(x.literal==='[]')return this.node('JSON_ARRAY()','json',{values:[]});
            return this.node(x.type==='json'?x.sql:'CAST('+x.sql+' AS JSON)','json');
        }
        if(name==='boolean')return this.node('app_boolean('+x.sql+')','boolean');
        if(['integer','bigint','smallint','int'].includes(name))return this.node('app_integer('+(x.type==='number'?'ROUND('+x.sql+',0)':x.sql)+', '+str(name)+')','number');
        if(name==='date')return this.node('app_date('+x.sql+')','date',{pgType:'date'});
        if(name==='timestamp'||name==='timestamptz')return this.node('app_timestamp('+x.sql+')','date',{pgType:name==='timestamptz'?'timestamp with time zone':'timestamp without time zone'});
        if(name==='numeric'||name==='double'||name.startsWith('numeric('))return this.node('CAST('+x.sql+' AS '+(name==='double'?'DOUBLE':name==='numeric'?'DECIMAL(65,20)':name.replace('numeric','DECIMAL'))+')','number');
        if(name==='geography')return {...x,type:'geometry'};
        if(name==='interval' && x.literal!==undefined) {
            let m=/^(\d+):(\d+):(\d+)$/.exec(x.literal);
            if(m)return this.node('INTERVAL '+(Number(m[1])*3600+Number(m[2])*60+Number(m[3]))+' SECOND','interval');
            m=/^(\d+) (day|hour|minute|second)s?$/.exec(x.literal);
            if(m)return this.node('INTERVAL '+m[1]+' '+m[2].toUpperCase(),'interval');
        }
        throw Error('Unsupported cast '+name);
    }
    expr(min) {
        let left=this.atom();
        while(this.i<this.tokens.length) {
            if(this.peek()==='::'&&95>=min){this.take();left=this.cast(left);continue;}
            if(this.peek()==='COLLATE'&&95>=min){this.take();const collation=this.take().replaceAll('"','');if(collation!=='C')throw Error('Collation needs explicit port: '+collation);left=this.node('('+left.sql+' COLLATE utf8mb4_0900_bin)',left.type);continue;}
            if(this.peek()==='AT' && 80>=min){this.take();this.need('TIME');this.need('ZONE');const zone=this.expr(81);left=this.node('app_local_time('+left.sql+', '+zone.sql+')','date',{pgType:'timestamp without time zone'});continue;}
            let op=this.peek(),count=1;
            if(op==='NOT'&&['IN','BETWEEN','LIKE','ILIKE'].includes(this.peek(1))){op+=' '+this.peek(1);count=2;}
            const priorities={'OR':10,'AND':20,'IS':30,'=':35,'<>':35,'!=':35,'<':35,'>':35,'<=':35,'>=':35,'LIKE':35,'NOT LIKE':35,'ILIKE':35,'NOT ILIKE':35,'IN':35,'NOT IN':35,'BETWEEN':35,'NOT BETWEEN':35,'~':40,'~*':40,'!~':40,'!~*':40,'@>':40,'<@':40,'?':40,'?&':40,'?|':40,'||':50,'+':60,'-':60,'*':70,'/':70,'%':70,'->':90,'->>':90,'#>':90,'#>>':90};
            const precedence=priorities[op];if(precedence===undefined||precedence<min)break;
            this.i+=count;
            if(op==='IS') {
                const not=this.eat('NOT');
                if(this.eat('DISTINCT')){this.need('FROM');let right=this.expr(36);[left,right]=this.jsonComparison(left,right);left=this.node((not?'':'NOT ')+'('+left.sql+' <=> '+right.sql+')','boolean');continue;}
                const rhs=this.take().toUpperCase();if(!['NULL','TRUE','FALSE','UNKNOWN'].includes(rhs))throw Error('Unsupported IS '+rhs);
                left=this.node('('+left.sql+' IS '+(not?'NOT ':'')+rhs+')','boolean');continue;
            }
            if(op==='IN'||op==='NOT IN'){
                if(this.tokens[this.i]==='('&&['SELECT','WITH'].includes(this.peek(1))){const query=this.atom();left=this.node('('+left.sql+' '+op+' '+query.sql+')','boolean');continue;}
                this.need('(');const values=this.list();left=this.node('('+left.sql+' '+op+' ('+values.map(x=>x.sql).join(', ')+'))','boolean');continue;
            }
            if(op.includes('BETWEEN')){const a=this.expr(36);this.need('AND');const b=this.expr(36);left=this.node('('+left.sql+' '+op+' '+a.sql+' AND '+b.sql+')','boolean');continue;}
            if(['=','<>','!='].includes(op)&&['ANY','ALL'].includes(this.peek())) {
                const mode=this.take();this.need('(');const array=this.expr(0);this.need(')');
                if(!array.values)throw Error('Nonliteral '+mode+' array needs an explicit port');
                const neg=op!=='='; if((mode==='ALL')!==neg)throw Error('Unsupported quantified comparison');
                left=this.node('('+left.sql+(neg?' NOT':'')+' IN ('+array.values.map(x=>x.sql).join(', ')+'))','boolean');continue;
            }
            let right=this.expr(precedence+1);
            if(['=','<>','!=','<','>','<=','>='].includes(op))[left,right]=this.jsonComparison(left,right);
            if(['->','->>','#>','#>>'].includes(op)) { const extract=op[0]==='#'?'app_json_path':'app_json_get';const sql=extract+'('+left.sql+', '+right.sql+')';left=this.node(op.endsWith('>>')?'app_json_scalar_text('+sql+')':sql,op.endsWith('>>')?'text':'json');continue; }
            if(['~','~*','!~','!~*'].includes(op)){
                const pattern=right.literal!==undefined?str(right.literal.replace(/\\[mMy]/g,'\\b')):right.sql;
                left=this.node((op[0]==='!'?'NOT ':'')+'REGEXP_LIKE('+left.sql+', '+pattern+', '+str(op.includes('*')?'i':'c')+')','boolean');continue;
            }
            if(op==='||'){const json=left.type==='json'||right.type==='json';left=this.node((json?'app_json_concat':'CONCAT')+'('+left.sql+', '+right.sql+')',json?'json':'text');continue;}
            if(op==='@>'||op==='<@'){left=this.node('JSON_CONTAINS('+(op==='@>'?left.sql+', '+right.sql:right.sql+', '+left.sql)+')','boolean');continue;}
            if(op==='?'||op==='?&'||op==='?|'){left=this.node('app_json_has_keys('+left.sql+', '+(op==='?'?'JSON_ARRAY('+right.sql+')':right.sql)+', '+(op==='?|'?'FALSE':'TRUE')+')','boolean');continue;}
            if(op==='-'&&left.type==='json'){left=this.node('app_json_remove('+left.sql+', '+(right.type==='json'?right.sql:'JSON_ARRAY('+right.sql+')')+')','json');continue;}
            if(['+','-'].includes(op)&&left.type==='date'&&right.type==='number'){left=this.node('('+left.sql+' '+op+' INTERVAL ('+right.sql+') DAY)','date',{pgType:left.pgType});continue;}
            let constant;
            if(op==='AND'&&(left.constant===false||right.constant===false))constant=false;
            if(op==='OR'&&(left.constant===true||right.constant===true))constant=true;
            if(Object.hasOwn(left,'constant')&&Object.hasOwn(right,'constant')) {
                if(op==='=')constant=left.constant===null||right.constant===null?null:left.constant===right.constant;
                if(op==='<>'||op==='!=')constant=left.constant===null||right.constant===null?null:left.constant!==right.constant;
                if(op==='AND')constant=left.constant===false||right.constant===false?false:left.constant===null||right.constant===null?null:!!left.constant&&!!right.constant;
                if(op==='OR')constant=left.constant===true||right.constant===true?true:left.constant===null||right.constant===null?null:!!left.constant||!!right.constant;
            }
            if(op==='AND'&&left.constant===true||op==='OR'&&left.constant===false){left=right;continue;}
            if(op==='AND'&&right.constant===true||op==='OR'&&right.constant===false)continue;
            const result=constant!==undefined?(constant===null?'NULL':constant?'TRUE':'FALSE'):'('+left.sql+' '+op+' '+right.sql+')';
            left=this.node(result,['OR','AND','=','<>','!=','<','>','<=','>=','LIKE','NOT LIKE'].includes(op)?'boolean':left.type,constant!==undefined?{constant}:{});
        }
        return left;
    }
    call(name,args) {
        if (['regexp_replace','regexp_split_to_table'].includes(name.toLowerCase()) && args[1]?.literal !== undefined) {
            args[1] = {...args[1], sql:str(args[1].literal.replace(/\\[mMy]/g,'\\b'))};
        }
        if(name.toLowerCase()==='jsonb_set' && args[1]?.literal?.startsWith('{')) {
            const path=args[1].literal;
            if(!/^\{[a-zA-Z0-9_,]*\}$/.test(path))throw Error('JSON path needs an explicit port');
            args[1]=this.node('JSON_ARRAY('+path.slice(1,-1).split(',').filter(Boolean).map(str).join(', ')+')','json');
        }
        const sql=args.map(x=>x.sql).join(', ');const n=name.toLowerCase();
        if(['btrim','trim','rtrim','ltrim'].includes(n))return this.node('app_trim('+args[0].sql+', '+(args[1]?.sql||"' '")+', '+str(n==='rtrim'?'TRAILING':n==='ltrim'?'LEADING':'BOTH')+')','text');
        if(n==='to_jsonb') {
            const value=args[0];const record=this.options.records?.[value.identifier];
            if(record){const values=record.flatMap(c=>[this.node(str(c.name)),this.node(this.options.identifierSql?.[value.identifier+'.'+c.name]||value.sql+'.'+q(c.name),c.type||kind(c.pgType),{pgType:c.pgType})]);return this.call('jsonb_build_object',values);}
            return this.node(value.type==='json'?value.sql:'CAST('+(['text','date','geometry'].includes(value.type)?'JSON_QUOTE('+this.jsonValue(value)+')':this.jsonValue(value))+' AS JSON)','json');
        }
        if(n==='regexp_replace' && args[3]?.literal!==undefined) {
            const flags=args[3].literal;
            if(!/^[gi]*$/.test(flags))throw Error('Regex flags need an explicit port');
            return this.node('REGEXP_REPLACE('+args.slice(0,3).map(x=>x.sql).join(', ')+', 1, '+(flags.includes('g')?'0':'1')+', '+str(flags.includes('i')?'i':'c')+')','text');
        }
        if(n==='regexp_replace'&&args.length===3)return this.node('REGEXP_REPLACE('+sql+", 1, 1, 'c')",'text');
        if(n==='convert_to'||n==='encode')return args[0];
        if(n==='hashtext'||n==='hashtextextended')return args[0];
        if(n==='pg_advisory_xact_lock')return this.node('app_transaction_lock('+args[0].sql+')','boolean');
        if(n==='sha256')return this.node('SHA2('+args[0].sql+', 256)','text');
        if(n==='row')return this.node('ROW('+sql+')','row',{values:args});
        if(n==='coalesce'||n==='nullif'){const value=args.find(a=>a.type!=='null');return this.node(n.toUpperCase()+'('+sql+')',value?.type||'text',{pgType:value?.pgType});}
        const map={jsonb_typeof:['app_json_type','text'],jsonb_array_length:['JSON_LENGTH','number'],jsonb_build_object:['JSON_OBJECT','json'],jsonb_build_array:['JSON_ARRAY','json'],length:['CHAR_LENGTH','number'],octet_length:['OCTET_LENGTH','number'],btrim:['TRIM','text'],clock_timestamp:['UTC_TIMESTAMP','date'],txid_current:['app_transaction_id','number'],st_makepoint:['POINT','geometry'],st_setsrid:['ST_SRID','geometry'],st_distance:['ST_Distance','number'],cardinality:['JSON_LENGTH','number'],split_part:['app_split_part','text'],jsonb_set:['app_json_set','json']};
        if(n==='clock_timestamp')return this.node('UTC_TIMESTAMP(6)','date');
        if(n==='jsonb_build_object'||n==='jsonb_build_array') {
            const values=args.map((a,i)=>(n==='jsonb_build_array'||i%2===1)?this.jsonValue(a):a.sql);
            return this.node(map[n][0]+'('+values.join(', ')+')','json',n==='jsonb_build_array'?{values:args}:{});
        }
        if(map[n])return this.node(map[n][0]+'('+sql+')',map[n][1]);
        if(known.has(n))return this.node(q(n)+'('+args.map((arg,index)=>compositeParameters.get(n)?.[index]&&this.options.records?.[arg.identifier]?this.call('to_jsonb',[arg]).sql:arg.sql).join(', ')+')',kind(known.get(n)));
        if(['greatest','least'].includes(n)){const value=args.find(a=>a.type!=='null');const nullableArgs=args.map((a,i)=>'COALESCE('+args.slice(i).concat(args.slice(0,i)).map(v=>v.sql).join(', ')+')');return this.node(n.toUpperCase()+'('+nullableArgs.join(', ')+')',value?.type||'text',{pgType:value?.pgType});}
        if(['max','min'].includes(n))return this.node(n.toUpperCase()+'('+sql+')',args[0]?.type||'text',{pgType:args[0]?.pgType});
        if(['abs','round','floor','ceil','char_length','count','sum','row_number'].includes(n))return this.node(n.toUpperCase()+'('+sql+')','number');
        if(n==='bool_and')return this.node('MIN('+sql+')','boolean');
        if(n==='format')return this.node('app_format('+args[0].sql+', JSON_ARRAY('+args.slice(1).map(a=>this.jsonValue(a)).join(', ')+'))','text');
        if(n==='array_append')return this.node('JSON_ARRAY_APPEND('+args[0].sql+", '$', "+this.jsonValue(args[1])+')','json');
        if(n==='array_to_string')return this.node('app_array_join('+sql+')','text');
        if(n==='translate')return this.node('app_translate('+sql+')','text');
        if(['lower','upper','trim','rtrim','ltrim','replace','regexp_replace','substr','substring','md5','left','right'].includes(n))return this.node(n.toUpperCase()+'('+sql+')','text');
        throw Error('Function needs an explicit port: '+name);
    }
    jsonValue(value) {
        if(value.type==='json')return 'CAST('+value.sql+' AS JSON)';
        if(value.type==='boolean')return 'CAST(IF('+value.sql+" IS NULL, 'null', IF("+value.sql+", 'true', 'false')) AS JSON)";
        if(value.type==='date') {
            if(value.pgType==='date')return "DATE_FORMAT("+value.sql+", '%Y-%m-%d')";
            const timestamp="TRIM(TRAILING '.' FROM TRIM(TRAILING '0' FROM DATE_FORMAT("+value.sql+", '%Y-%m-%dT%H:%i:%s.%f')))";
            return value.pgType?.includes('without')?timestamp:'CONCAT('+timestamp+", '+00:00')";
        }
        if(value.type==='geometry')return 'app_geography_text('+value.sql+')';
        return value.sql;
    }
    jsonComparison(left,right) {
        const convert=(a,b)=>{
            if(a.type==='json'&&b.literal!==undefined){JSON.parse(b.literal);return {...b,sql:'CAST('+b.sql+' AS JSON)',type:'json'};}
            return b;
        };
        return [convert(right,left),convert(left,right)];
    }
    jsonText(value) {
        const sql=this.jsonValue(value);
        return "COALESCE("+(['text','date','geometry'].includes(value.type)?'JSON_QUOTE('+sql+')':'CAST('+sql+' AS CHAR CHARACTER SET utf8mb4)')+", 'null')";
    }
}
function expression(sql, options) { return new Parser(sql,options).parse(); }
module.exports={expression,Parser,tokenize,kind,str,q};
if(require.main===module) {
    let passed=0;const failed=[];
    for(const t of Object.values(manifest.tables))for(const c of t.checks){try{c.mysql=expression(c.expression,{columns:Object.fromEntries(t.columns.map(c=>[c.name,c]))}).sql;passed++;}catch(e){failed.push({table:t.name,check:c.name,error:e.message,expression:c.expression});}}
    require('fs').writeFileSync(require('path').join(__dirname,'mysql-check-port-results.json'),JSON.stringify({passed,failed},null,2));
    console.log(JSON.stringify({passed,failed:failed.length,examples:failed.slice(0,8)},null,2));
}
