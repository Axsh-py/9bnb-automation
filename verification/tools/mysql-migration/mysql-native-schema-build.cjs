// One-time, local migration inventory. Its input is the reviewed schema-only export.
// Generated structure is not a deployable schema until its guard manifest is fully ported.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const input = fs.readFileSync(path.join(__dirname, 'mysql-source-schema-20261205.sql'), 'utf8');
const root = path.resolve(__dirname, '../../../laravel-microservice');

function split(sql, separator = ',') {
    let depth = 0, quoted = false, start = 0;
    const pieces = [];
    for (let i = 0; i < sql.length; i++) {
        if (sql[i] === "'") {
            if (quoted && sql[i + 1] === "'") { i++; continue; }
            quoted = !quoted;
        }
        if (quoted) continue;
        if ('(['.includes(sql[i])) depth++;
        if (')]'.includes(sql[i])) depth--;
        if (sql[i] === separator && depth === 0) { pieces.push(sql.slice(start, i).trim()); start = i + 1; }
    }
    pieces.push(sql.slice(start).trim());
    return pieces;
}
const quote = s => '`' + s.replaceAll('`', '``') + '`';
const short = s => s.length <= 64 ? s : s.slice(0, 47) + '_' + crypto.createHash('sha256').update(s).digest('hex').slice(0, 16);
function type(pg) {
    return pg.replace(/character varying\((\d+)\)/, 'VARCHAR($1)')
        .replace(/character\((\d+)\)/, 'CHAR($1)')
        .replace(/timestamp(?:\((\d+)\))? (?:with|without) time zone/, (_, precision) => 'DATETIME('+(precision ?? '6')+')')
        .replace(/\bjsonb\b/, 'JSON').replace(/\buuid\b/, 'CHAR(36)')
        .replace(/\btext\b/, 'LONGTEXT').replace(/\bboolean\b/, 'TINYINT(1)')
        .replace(/\binteger\b/, 'INT').replace(/\bbigint\b/, 'BIGINT')
        .replace(/\bsmallint\b/, 'SMALLINT').replace(/\bnumeric\b/, 'DECIMAL')
        .replace(/\bdouble precision\b/, 'DOUBLE').replace(/\breal\b/, 'FLOAT')
        .replace(/\bdate\b/, 'DATE').replace(/\bbytea\b/, 'LONGBLOB');
}
const tables = {};
for (const match of input.matchAll(/^CREATE TABLE public\.(\w+) \(([\s\S]*?)\n\);/gm)) {
    const table = {name: match[1], columns: [], checks: [], keys: [], foreignKeys: [], indexes: []};
    for (const clause of split(match[2])) {
        const check = /^CONSTRAINT (\w+) CHECK \(([\s\S]*)\)$/.exec(clause);
        if (check) { table.checks.push({name: check[1], expression: check[2]}); continue; }
        const column = /^("?[\w]+"?) ([\s\S]+)$/.exec(clause);
        if (!column) throw Error('Unrecognised table clause: ' + clause);
        const name = column[1].replaceAll('"', '');
        const definition = column[2];
        const parts = definition.split(/ (?=DEFAULT |NOT NULL|GENERATED ALWAYS)/);
        table.columns.push({name, pgType: parts[0], definition, mysqlType: type(parts[0]), nullable: !definition.includes('NOT NULL')});
    }
    tables[table.name] = table;
}
for (const m of input.matchAll(/^ALTER TABLE ONLY public\.(\w+)\n\s+ADD CONSTRAINT (\w+) ([\s\S]*?);/gm)) {
    const t = tables[m[1]];
    if (!t) throw Error('Constraint on missing table ' + m[1]);
    const object = {name: m[2], definition: m[3]};
    if (m[3].startsWith('FOREIGN KEY')) t.foreignKeys.push(object);
    else if (/^(PRIMARY KEY|UNIQUE)/.test(m[3])) t.keys.push(object);
    else throw Error('Unrecognised constraint: ' + m[3]);
}
for (const m of input.matchAll(/^CREATE (UNIQUE )?INDEX (\w+) ON public\.(\w+) USING (\w+) ([\s\S]*?);/gm)) {
    if (!tables[m[3]]) throw Error('Index on missing table');
    tables[m[3]].indexes.push({name: m[2], unique: !!m[1], method: m[4], expression: m[5]});
}
for (const m of input.matchAll(/^ALTER TABLE ONLY public\.(\w+) ALTER COLUMN (\w+) SET DEFAULT nextval\(/gm)) {
    const column = tables[m[1]].columns.find(c => c.name === m[2]);
    if (!column) throw Error('Sequence on missing column');
    column.autoIncrement = true;
}
for (const m of input.matchAll(/^ALTER TABLE public\.(\w+) ALTER COLUMN (\w+) ADD GENERATED (?:ALWAYS|BY DEFAULT) AS IDENTITY \(/gm)) {
    const column = tables[m[1]].columns.find(c => c.name === m[2]);
    if (!column) throw Error('Identity on missing column');
    column.autoIncrement = true;
}
const triggers = [...input.matchAll(/^CREATE (CONSTRAINT )?TRIGGER (\w+) (BEFORE|AFTER) ([\s\S]*?) ON public\.(\w+) (DEFERRABLE INITIALLY DEFERRED )?FOR EACH ROW EXECUTE FUNCTION public\.(\w+)\((.*?)\);/gm)]
    .map(m => ({name: m[2], timing: m[3], events: m[4].split(' OR '), table: m[5], deferred: !!m[6], routine: m[7], args: m[8]}));
if (triggers.length !== (input.match(/^CREATE (?:CONSTRAINT )?TRIGGER/gm) || []).length) throw Error('A trigger was not inventoried');
const functions = [...input.matchAll(/CREATE FUNCTION public\.(\w+)\(([\s\S]*?)\) RETURNS ([\s\S]*?)\n    LANGUAGE (\w+)[\s\S]*?AS (\$\w*\$)([\s\S]*?)\5;/g)]
    .map(m => ({name: m[1], args: m[2], returns: m[3], language: m[4], body: m[6]}));
if (functions.length !== (input.match(/^CREATE FUNCTION public\./gm) || []).length) throw Error('A function was not inventoried');
const manifest = {sourceSha256: crypto.createHash('sha256').update(input).digest('hex'), tables, functions, triggers};
fs.writeFileSync(path.join(__dirname, 'mysql-contract-source.json'), JSON.stringify(manifest, null, 2));
console.log(JSON.stringify({tables: Object.keys(tables).length, checks: Object.values(tables).reduce((n,t)=>n+t.checks.length,0), functions: functions.length, triggers: triggers.length, deferred: triggers.filter(t=>t.deferred).length}));
module.exports = {manifest, split, type, quote, short, root};
