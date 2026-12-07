const fs=require('node:fs'),path=require('node:path');
const {manifest,split,type,quote,short,root}=require('./mysql-native-schema-build.cjs');
const {expression}=require('./mysql-expression-port.cjs');
const statements=[], indexes=[], foreignKeys=[], checkRules={};
const nativeType=c=>c.pgType.startsWith('public.geography')?'POINT':c.mysqlType;
const columnMap=t=>Object.fromEntries(t.columns.map(c=>[c.name,c]));
for(const table of Object.values(manifest.tables)) {
    if(table.name==='migrations')continue;
    const columns=[];
    for(const c of table.columns) {
        let definition=quote(c.name)+' '+nativeType(c);
        if(c.pgType.startsWith('public.geography')) {
            definition+=' NULL SRID 4326';
        } else {
            if(!c.nullable)definition+=' NOT NULL';
            const d=/ DEFAULT (.*?)(?: NOT NULL)?$/.exec(c.definition);
            if(d) {
                let value=d[1].replace(/ NOT NULL$/,'');
                if(value==='txid_current()') value='0';
                else value=expression(value,{columns:columnMap(table)}).sql;
                if(c.mysqlType==='LONGTEXT'||c.mysqlType==='JSON')value='('+value+')';
                if(value==='UTC_TIMESTAMP(6)')value='CURRENT_TIMESTAMP('+(/DATETIME\((\d)\)/.exec(c.mysqlType)?.[1]||'6')+')';
                definition+=' DEFAULT '+value;
            }
            if(c.autoIncrement)definition+=' AUTO_INCREMENT';
        }
        columns.push(definition);
    }
    for(const key of table.keys) {
        const m=/^(PRIMARY KEY|UNIQUE) \((.*?)\)/.exec(key.definition);
        if(!m)throw Error('Unsupported key '+key.definition);
        const members=split(m[2]).map(c=> {
            const name=c.replaceAll('"','');const field=table.columns.find(c=>c.name===name);
            if(field && (field.mysqlType==='LONGTEXT' || /^VARCHAR\((\d+)\)$/.test(field.mysqlType) && Number(RegExp.$1)>500)) {
                if(m[1]==='PRIMARY KEY')throw Error('Text primary key needs an explicit port');
                const digest=short('_key_'+key.name+'_'+name);
                columns.push(quote(digest)+' CHAR(64) GENERATED ALWAYS AS (SHA2('+quote(name)+',256)) STORED INVISIBLE');
                return quote(digest);
            }
            return quote(name);
        });
        columns.push((m[1]==='PRIMARY KEY'?'PRIMARY KEY':'UNIQUE KEY '+quote(short(key.name)))+' ('+members.join(', ')+')');
    }
    for(const index of table.indexes) {
        if(index.method==='gist') {
            // Nullable geography cannot have a MySQL SPATIAL index. Coordinate
            // indexes retain an indexed bounding-box path; exact distance remains ellipsoidal.
            columns.push('KEY '+quote(short(index.name.replace('_gist_idx','_coordinates_idx')))+' (`latitude`, `longitude`)');
            continue;
        }
        const m=/^\(([\s\S]*?)\)(?: WHERE ([\s\S]+))?$/.exec(index.expression);
        if(!m)throw Error('Unsupported index '+index.expression);
        const parts=split(m[1]);const generated=[];
        for(let i=0;i<parts.length;i++) {
            let component=parts[i].replaceAll('"','');
            const direction=/ (ASC|DESC)$/.exec(component)?.[1] || '';
            component=component.replace(/ (ASC|DESC)$/,'');
            const field=table.columns.find(c=>c.name===component);
            if(!field || index.unique && m[2]) {
                const name=short('_idx_'+index.name+'_'+i);
                let value;
                if(field)value=quote(field.name);
                else if(component==='md5((scope)::text)')value='MD5(CAST(`scope` AS CHAR CHARACTER SET utf8mb4))';
                else throw Error('Functional index requires an explicit port: '+component);
                if(m[2])value='IF('+expression(m[2],{columns:columnMap(table)}).sql+', '+value+', NULL)';
                columns.push(quote(name)+' '+(field?nativeType(field):'CHAR(32)')+' GENERATED ALWAYS AS ('+value+') STORED INVISIBLE');
                generated.push(quote(name));
            } else {
                const prefix=!index.unique && (/LONGTEXT/.test(field.mysqlType)||/VARCHAR\((\d+)\)/.test(field.mysqlType)&&Number(RegExp.$1)>500)?'(500)':'';
                generated.push(quote(field.name)+prefix+(direction?' '+direction:''));
            }
        }
        columns.push((index.unique?'UNIQUE KEY ':'KEY ')+quote(short(index.name))+' ('+generated.join(', ')+')');
    }
    for(const f of table.foreignKeys) {
        let definition=f.definition.replace(/public\./g,'').replace(/"(\w+)"/g,'$1');
        const m=/^FOREIGN KEY \((.*?)\) REFERENCES (\w+)\((.*?)\)(.*)$/.exec(definition);
        if(!m)throw Error('Unsupported foreign key '+definition);
        definition='FOREIGN KEY ('+split(m[1]).map(quote).join(', ')+') REFERENCES '+quote(m[2])+' ('+split(m[3]).map(quote).join(', ')+')'+m[4];
        columns.push('CONSTRAINT '+quote(short(f.name))+' '+definition);
        foreignKeys.push(f.name);
    }
    statements.push('CREATE TABLE '+quote(table.name)+' (\n  '+columns.join(',\n  ')+'\n) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin ROW_FORMAT=DYNAMIC;');
    checkRules[table.name]=table.checks.map(c=>({name:c.name,expression:expression(c.expression,{columns:columnMap(table),prefix:'NEW'}).sql}));
    for(const c of table.columns.filter(c=>c.pgType==='boolean'))checkRules[table.name].push({name:table.name+'_'+c.name+'_boolean',expression:'NEW.'+quote(c.name)+' IN (0,1)'});
    for(const c of table.columns.filter(c=>['latitude','longitude'].includes(c.name))){const bound=c.name==='latitude'?90:180;checkRules[table.name].push({name:table.name+'_'+c.name+'_bounds',expression:'NEW.'+quote(c.name)+' BETWEEN -'+bound+' AND '+bound});}
}
const schemaDir=path.join(root,'database/schema');fs.mkdirSync(schemaDir,{recursive:true});
fs.writeFileSync(path.join(schemaDir,'mysql-tables.sql'),'-- Empty-database schema creation; forward and circular references are resolved before any data is inserted.\nSET SESSION FOREIGN_KEY_CHECKS=0;\n'+statements.join('\n\n')+'\nSET SESSION FOREIGN_KEY_CHECKS=1;\n');
fs.writeFileSync(path.join(__dirname,'mysql-native-row-checks.json'),JSON.stringify(checkRules,null,2));
console.log(JSON.stringify({tables:statements.length,foreignKeys:foreignKeys.length,rowChecks:Object.values(checkRules).flat().length}));
