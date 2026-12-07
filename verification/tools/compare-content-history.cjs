const fs=require('node:fs');
const [beforeFile,afterFile,outputFile]=process.argv.slice(2);
if(!outputFile)throw new Error('Usage: compare-content-history.cjs <before.jsonl> <after.jsonl> <result.json>');
function read(file){const b=fs.readFileSync(file);const text=b.toString(b[0]===255&&b[1]===254?'utf16le':'utf8').replace(/^\uFEFF/,'');return text.split(/\r?\n/).filter(l=>l.startsWith('{')).map(l=>JSON.parse(l));}
function stable(v){return JSON.stringify(v,(_,value)=>value&&typeof value==='object'&&!Array.isArray(value)?Object.fromEntries(Object.keys(value).sort().map(k=>[k,value[k]])):value);}
const before=read(beforeFile),after=new Map(read(afterFile).map(row=>[row.table,row.rows]));
const tables=before.map(({table,rows})=>{const current=after.get(table)||[];const counts=new Map();for(const row of current){const key=stable(row);counts.set(key,(counts.get(key)||0)+1);}let altered=0;for(const row of rows){const key=stable(row);if(!(counts.get(key)>0))altered++;else counts.set(key,counts.get(key)-1);}return {table,before:rows.length,after:current.length,changed_or_missing:altered};});
const passed=tables.every(t=>t.changed_or_missing===0);
fs.writeFileSync(outputFile,JSON.stringify({passed,tables},null,2));
console.log(JSON.stringify({passed,tables}));
if(!passed)process.exitCode=1;
