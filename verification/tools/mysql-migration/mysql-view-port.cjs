const fs=require('node:fs'),path=require('node:path');
const {compile}=require('./mysql-query-port.cjs');
const {root}=require('./mysql-native-schema-build.cjs');
const source=fs.readFileSync(path.join(__dirname,'mysql-source-schema-20261205.sql'),'utf8');
const views=[...source.matchAll(/CREATE VIEW public\.(\w+) AS\n([\s\S]*?);/g)].map(m=>'CREATE VIEW `'+m[1]+'` AS '+compile(m[2]).sql+';');
if(views.length!==2)throw Error('View coverage is incomplete');
fs.writeFileSync(path.join(root,'database/schema/mysql-views.sql'),views.join('\n\n')+'\n');
console.log({views:views.length});
