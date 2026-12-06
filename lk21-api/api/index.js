const path = require('path');
const moduleAlias = require('module-alias');

// Force static file tracing (@vercel/nft) to bundle runtime deps referenced via `@/*` aliases.
require('axios');
require('cheerio');
require('cors');
require('dotenv');
require('express');
require('morgan');

moduleAlias.addAlias('@', path.join(__dirname, '..', 'dist'));

const server = require('../dist/server');
module.exports = server.default || server;
