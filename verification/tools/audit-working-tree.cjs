const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');

const root = process.cwd();
const [beforeFile, outputFile] = process.argv.slice(2);
if (!beforeFile || !outputFile) throw new Error('Usage: node audit-working-tree.cjs <before-manifest> <output-json>');
const before = JSON.parse(fs.readFileSync(beforeFile, 'utf8').replace(/^\uFEFF/, ''));
const candidates = execFileSync('git', ['ls-files', '--cached', '--others', '--exclude-standard', '-z'], { encoding: 'utf8' }).split('\0').filter(Boolean);
const candidateSet = new Set(candidates);
const previous = new Map(before.map(row => [row.path.replaceAll('\\', '/'), row]));
const secrets = [];
const envFile = path.join(root, 'laravel-microservice/.env');
if (fs.existsSync(envFile)) {
    for (const line of fs.readFileSync(envFile, 'utf8').split(/\r?\n/)) {
        const match = /^([A-Z0-9_]*(?:API_KEY|SECRET|TOKEN|APP_KEY))=(.+)$/.exec(line);
        if (match) {
            const value = match[2].trim().replace(/^(['"])(.*)\1$/, '$2');
            if (value.length >= 16) secrets.push(value);
        }
    }
}
function classify(file) {
    if (file.endsWith('/.gitkeep')) return ['A', 'Existing directory placeholder; staging state preserved.'];
    if (file.startsWith('verification/tools/')) return ['A', 'Reusable verification tooling with explicit input arguments.'];
    if (/^_(?:.*_review|prepatch_baseline)\//.test(file) || /\.before-/.test(file)) return ['F', 'Prior development snapshot; preserved locally and excluded.'];
    if (/^verification\/.*\.cjs$/.test(file)) return ['F', 'One-off validation script; archived and replaced by reusable tools.'];
    if (/\.(?:dump|sql)$/.test(file) || /^verification\/(?!tools\/|README\.md|\.gitkeep)/.test(file)) return ['G', 'Generated/local verification artifact; preserved outside commit candidates.'];
    if (/\/storage\/logs\/.*\.php$/.test(file)) return ['F', 'One-off inspection helper; archived outside runtime storage.'];
    if (/\/tests\/|\/phpunit\.xml$/.test(file)) return ['C', 'Application and database regression coverage.'];
    if (/\/database\/migrations\//.test(file)) return ['B', 'Versioned database schema and audit/ownership constraints.'];
    if (/\.md$/.test(file) || /^docs\//.test(file)) return ['D', 'Project, operations or verification documentation.'];
    if (/content-studio|ContentStudioController|PreviewContentDraft/.test(file) || /\/resources\/|\/public\//.test(file)) return ['E', 'Runtime client presentation/assets.'];
    if (/^(?:laravel-microservice|deployment|integration|verification\/tools|control-console)\//.test(file) || /^(?:\.gitignore|compose(?:\.override)?\.yaml|README\.md)$/.test(file)) return ['A', 'Application, integration, development environment or reusable verification tooling.'];
    return ['H', 'Unrelated or unexplained file requiring explicit review.'];
}
const findings = [];
const rows = [...new Set([...previous.keys(), ...candidates])].sort().map(file => {
    const location = path.join(root, file);
    const exists = fs.existsSync(location);
    const bytes = exists ? fs.readFileSync(location) : null;
    const hash = bytes ? crypto.createHash('sha256').update(bytes).digest('hex').toUpperCase() : null;
    const [category, reason] = classify(file);
    if (candidateSet.has(file) && bytes && bytes.length < 3000000 && !/\.(?:png|jpg|jpeg|ico|woff2?)$/.test(file)) {
        const text = bytes.toString('utf8');
        if (secrets.some(secret => text.includes(secret)) || /sk-ant-[a-zA-Z0-9_-]{24,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/.test(text)) {
            findings.push({ file, issue: 'Possible credential; value withheld.' });
        }
    }
    return { file, category, reason, commitCandidate: candidateSet.has(file), exists, changedSinceAuditStart: exists ? !previous.has(file) || previous.get(file).sha256 !== hash : previous.has(file), sha256: hash };
});
const output = { generatedAt: new Date().toISOString(), counts: Object.fromEntries('ABCDEFGH'.split('').map(c => [c, rows.filter(r => r.category === c).length])),
    candidateCount: candidates.length, credentialFindings: findings, files: rows };
fs.writeFileSync(outputFile, JSON.stringify(output, null, 2));
console.log(JSON.stringify({ counts: output.counts, candidateCount: output.candidateCount, credentialFindings: findings }));
if (findings.length || rows.some(r => r.category === 'H')) process.exitCode = 1;
