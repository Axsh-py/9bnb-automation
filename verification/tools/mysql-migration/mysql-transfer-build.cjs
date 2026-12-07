// One-time artifact builder. Runtime imports use the fixed reviewed manifest, never a SQL translator.
const fs=require('node:fs'),path=require('node:path');
const {manifest,root,split,quote}=require('./mysql-native-schema-build.cjs');
const checks=require('./mysql-native-row-checks.json');
const pgq=n=>'"'+n.replaceAll('"','""')+'"';
const str=s=>"'"+s.replaceAll("'","''")+"'";
const tables=[];
const statements=["-- Run with psql -X -q -A -t -v ON_ERROR_STOP=1. Contains private historical data: protect the output.","BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;","SET LOCAL TIME ZONE 'UTC';","SET LOCAL datestyle='ISO, YMD';", "SELECT jsonb_build_object('kind','header','format','9bnb-pg-mysql-v1','schema_sha256',"+str(manifest.sourceSha256)+",'exported_at',clock_timestamp(),'snapshot',txid_current_snapshot()::text)::text;"];
for(const t of Object.values(manifest.tables)) {
    const expected=t.columns.map(c=>({name:c.name,type:c.pgType.replace(/^public\./,'')}));
    statements.push('DO $schema_check$ BEGIN IF (SELECT jsonb_agg(jsonb_build_object(\'name\',a.attname,\'type\',format_type(a.atttypid,a.atttypmod)) ORDER BY a.attnum) FROM pg_attribute a WHERE a.attrelid='+str('public.'+t.name)+'::regclass AND a.attnum>0 AND NOT a.attisdropped) IS DISTINCT FROM '+str(JSON.stringify(expected))+"::jsonb THEN RAISE EXCEPTION 'Source schema changed: "+t.name+"'; END IF; END $schema_check$;");
    const pk=split(t.keys.find(k=>k.definition.startsWith('PRIMARY KEY')).definition.match(/\((.*?)\)/)[1]).map(n=>n.replaceAll('"',''));
    const cols=t.columns.map(c=>{
        let source=pgq(c.name)+'::text',target='CAST('+quote(c.name)+' AS CHAR CHARACTER SET utf8mb4)';
        if(c.pgType.startsWith('timestamp')) {
            source='to_char('+pgq(c.name)+", 'YYYY-MM-DD HH24:MI:SS.US')";
            target='DATE_FORMAT('+quote(c.name)+", '%Y-%m-%d %H:%i:%s.%f')";
        } else if(c.pgType==='jsonb')target='app_json_text('+quote(c.name)+')';
        else if(c.pgType==='boolean')target='CASE '+quote(c.name)+" WHEN 1 THEN 'true' WHEN 0 THEN 'false' END";
        else if(c.pgType.startsWith('public.geography'))target='app_geography_text('+quote(c.name)+')';
        return {name:c.name,pg_type:c.pgType,generated:c.definition.includes('GENERATED ALWAYS AS'),identity:!!c.autoIncrement,source_sql:source,target_sql:target};
    });
    const foreignKeys=t.foreignKeys.map(f=>{
        const m=/FOREIGN KEY \((.*?)\) REFERENCES public\.(\w+)\((.*?)\)/.exec(f.definition);
        if(!m)throw Error(f.definition);
        return {name:f.name,columns:split(m[1]).map(n=>n.replaceAll('"','')),target_table:m[2],target_columns:split(m[3]).map(n=>n.replaceAll('"',''))};
    });
    tables.push({name:t.name,primary_key:pk,columns:cols,foreign_keys:foreignKeys,checks:(checks[t.name]||[]).map(c=>({name:c.name,sql:c.expression.replaceAll('NEW.','')}))});
    const identity=t.columns.find(c=>c.autoIncrement);
    const next=identity?"COALESCE((SELECT (last_value+1)::text FROM pg_sequences WHERE schemaname='public' AND sequencename=split_part(pg_get_serial_sequence("+str('public.'+t.name)+','+str(identity.name)+"),'.',2)),'1')":'NULL::text';
    statements.push('SELECT jsonb_build_object(\'kind\',\'table\',\'name\','+str(t.name)+",'count',count(*),'sequence_next',"+next+")::text FROM public."+pgq(t.name)+';');
    statements.push('SELECT jsonb_build_object(\'kind\',\'row\',\'table\','+str(t.name)+",'values',jsonb_build_array("+cols.map(c=>c.source_sql).join(',')+'))::text FROM public.'+pgq(t.name)+' ORDER BY '+pk.map(pgq).join(',')+';');
    statements.push('SELECT jsonb_build_object(\'kind\',\'end_table\',\'name\','+str(t.name)+')::text;');
}
statements.push('COMMIT;',"SELECT jsonb_build_object('kind','complete','tables',"+tables.length+")::text;");
fs.writeFileSync(path.join(root,'database/schema/mysql-source-contract.json'),JSON.stringify({format:'9bnb-pg-mysql-v1',schema_sha256:manifest.sourceSha256,tables},null,2)+'\n');
fs.mkdirSync(path.join(root,'database/export'),{recursive:true});
fs.writeFileSync(path.join(root,'database/export/postgresql-to-mysql.sql'),statements.join('\n')+'\n');
const validation=[];
for(const t of tables) {
    for(const c of t.checks)validation.push('SELECT '+str(c.name)+' AS contract_name, COUNT(*) AS violations FROM '+quote(t.name)+' WHERE ('+c.sql+') IS FALSE');
    for(const f of t.foreign_keys)validation.push('SELECT '+str(f.name)+' AS contract_name, COUNT(*) AS violations FROM '+quote(t.name)+' child WHERE '+f.columns.map(c=>'child.'+quote(c)+' IS NOT NULL').join(' AND ')+' AND NOT EXISTS(SELECT 1 FROM '+quote(f.target_table)+' parent WHERE '+f.columns.map((c,i)=>'parent.'+quote(f.target_columns[i])+'=child.'+quote(c)).join(' AND ')+')');
}
validation.push("SELECT 'unvalidated_committed_contracts' AS contract_name,COUNT(*) AS violations FROM app_deferred_contract_checks");
fs.writeFileSync(path.join(root,'database/schema/mysql-verify-data.sql'),'SELECT contract_name,violations FROM (\n'+validation.join('\nUNION ALL\n')+'\n) invalid_rows WHERE violations>0;\n');
console.log({tables:tables.length});
