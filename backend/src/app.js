'use strict';

/** Builds the Express app. No `listen` here so tests can use it with supertest. */
const path = require('path');
const express = require('express');
const helmet = require('helmet');
const cors = require('cors');
const hpp = require('hpp');
const pinoHttp = require('pino-http');
const { env } = require('./config/env');
const logger = require('./config/logger');
const { globalLimiter } = require('./middleware/rateLimit');
const { notFound, errorHandler } = require('./middleware/error');
const apiRouter = require('./routes');
const healthRoutes = require('./modules/health/routes');

const app = express();

app.disable('x-powered-by');
app.set('trust proxy', env.TRUST_PROXY);

app.use(
  pinoHttp({
    logger,
    autoLogging: { ignore: (req) => req.url.endsWith('/health') },
    serializers: {
      req: (req) => ({ id: req.id, method: req.method, url: req.url }),
      res: (res) => ({ statusCode: res.statusCode }),
    },
    customLogLevel: (req, res, err) => {
      if (err || res.statusCode >= 500) return 'error';
      if (res.statusCode >= 400) return 'warn';
      return 'info';
    },
  }),
);

app.use(
  helmet({
    // The demo runs over plain HTTP on the local network. Helmet's default
    // `upgrade-insecure-requests` would make browsers fetch the admin panel's
    // own CSS and JS over HTTPS, which fails there. Everything else stays.
    contentSecurityPolicy: { directives: { upgradeInsecureRequests: null } },
  }),
);
app.use(cors({ origin: env.CORS_ORIGINS }));
app.use(express.json({ limit: '100kb' }));
app.use(hpp());

// Local photo storage (STORAGE_DRIVER=local). File names are random 128-bit keys; no
// directory listing, no dotfiles. Cross-origin embedding is allowed for images only.
if (env.STORAGE_DRIVER === 'local') {
  app.use(
    '/uploads',
    (req, res, next) => {
      res.set('Cross-Origin-Resource-Policy', 'cross-origin');
      next();
    },
    express.static(env.UPLOAD_DIR_ABS, {
      index: false,
      dotfiles: 'deny',
      redirect: false,
      maxAge: '7d',
      immutable: true,
    }),
  );
}

// The web admin panel: the React build of admin-web/ (npm run build writes it
// here). It signs in through the API like the app (only ADMIN accounts get in).
// Never cached, so a new build shows at once.
app.use(
  '/admin',
  express.static(path.join(__dirname, '..', 'public', 'admin'), {
    dotfiles: 'deny',
    setHeaders: (res) => res.set('Cache-Control', 'no-store'),
  }),
);

app.use('/health', healthRoutes);
app.use('/api', globalLimiter);
app.use('/api/v1', apiRouter);

app.use(notFound);
app.use(errorHandler);

module.exports = app;
