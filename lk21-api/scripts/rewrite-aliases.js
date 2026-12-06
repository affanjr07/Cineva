const fs = require('fs');
const path = require('path');

const distDir = path.resolve(__dirname, '..', 'dist');

function walkJsFiles(dir) {
    const entries = fs.readdirSync(dir, { withFileTypes: true });
    const files = [];
    for (const entry of entries) {
        const fullPath = path.join(dir, entry.name);
        if (entry.isDirectory()) {
            files.push(...walkJsFiles(fullPath));
        } else if (entry.isFile() && entry.name.endsWith('.js')) {
            files.push(fullPath);
        }
    }
    return files;
}

if (!fs.existsSync(distDir)) {
    throw new Error(`Compiled output directory not found: ${distDir}`);
}

const jsFiles = walkJsFiles(distDir);
const aliasPattern = /require\((['"])@\/([^'"]+)\1\)/g;

for (const filePath of jsFiles) {
    const original = fs.readFileSync(filePath, 'utf8');
    const relDir = path.relative(distDir, path.dirname(filePath)).replace(/\\/g, '/');

    const rewritten = original.replace(aliasPattern, (_match, quote, subPath) => {
        let relativeTarget = path.posix.relative(relDir, subPath);
        if (!relativeTarget.startsWith('.')) {
            relativeTarget = `./${relativeTarget}`;
        }
        return `require(${quote}${relativeTarget}${quote})`;
    });

    if (rewritten !== original) {
        fs.writeFileSync(filePath, rewritten, 'utf8');
    }
}
