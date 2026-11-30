'use strict';

/** Builds the Express app. No `listen` here so tests can use it with supertest. */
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

app.use(helmet());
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

app.use('/health', healthRoutes);
app.use('/api', globalLimiter);
app.use('/api/v1', apiRouter);

app.use(notFound);
app.use(errorHandler);

module.exports = app;
