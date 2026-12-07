// Build-time only. Runtime migrations execute the committed, reviewed SQL artifacts.
const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');

for (const name of ['native-schema-build', 'table-port', 'routine-port', 'trigger-port', 'view-port', 'transfer-build']) {
    execFileSync(process.execPath, [path.join(__dirname, 'mysql-' + name + '.cjs')], {stdio: 'pipe'});
}
const routines = JSON.parse(fs.readFileSync(path.join(__dirname, 'mysql-routine-port-status.json')));
const triggers = JSON.parse(fs.readFileSync(path.join(__dirname, 'mysql-trigger-port-status.json')));
const unsupported = routines.remaining.filter(item =>
    item.reason !== 'Trigger routine is installed through its table bindings'
    && !(item.name === 'seo_plan_due' && item.reason === 'Overload must be consolidated into the three-argument routine'));
if (unsupported.length || triggers.remaining.length) {
    throw new Error('An application database contract is not compiled: ' + JSON.stringify([...unsupported, ...triggers.remaining]));
}
console.log(JSON.stringify({nativeRoutines: routines.completed.length, triggerBindings: triggers.completed.length, unsupported: 0}));
