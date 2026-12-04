'use strict';

/**
 * /api/v1/me/payments, /api/v1/me/wallet (auth) and the public
 * /api/v1/payments/esewa/{success,failure} pages eSewa sends the payer back to.
 */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const logger = require('../../config/logger');
const schema = require('./schema');
const service = require('./service');

const myPayments = express.Router();
myPayments.get(
  '/:id',
  validate({ params: schema.idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await service.get(req.user.id, req.params.id) });
  }),
);
myPayments.post(
  '/:id/verify',
  validate({ params: schema.idParams, body: schema.verify }),
  asyncHandler(async (req, res) => {
    res.json({ data: await service.verify(req.user.id, req.params.id, req.body) });
  }),
);
myPayments.post(
  '/:id/simulate',
  validate({ params: schema.idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await service.simulate(req.user.id, req.params.id) });
  }),
);

const myWallet = express.Router();
myWallet.get(
  '/',
  asyncHandler(async (req, res) => {
    res.set('Cache-Control', 'no-store');
    res.json({ data: await service.wallet(req.user.id) });
  }),
);
myWallet.post(
  '/top-up',
  validate({ body: schema.topUp }),
  asyncHandler(async (req, res) => {
    res.status(201).json({ data: await service.topUp(req.user.id, req.body.amountNpr) });
  }),
);

/** A tiny page for the WebView (or a browser) while the app takes over. */
function page(res, status, title, message) {
  res
    .status(status)
    .type('html')
    .set('Cache-Control', 'no-store')
    .send(
      `<!doctype html><html><head><meta charset="utf-8">` +
        `<meta name="viewport" content="width=device-width,initial-scale=1">` +
        `<title>${title}</title></head>` +
        `<body style="font-family:sans-serif;text-align:center;padding:48px 24px">` +
        `<h1 style="font-size:22px">${title}</h1><p>${message}</p></body></html>`,
    );
}

const esewaReturn = express.Router();
esewaReturn.get(
  '/success',
  asyncHandler(async (req, res) => {
    const parsed = schema.successQuery.safeParse(req.query);
    if (!parsed.success) {
      return page(res, 400, 'Payment not confirmed', 'Return to BHET to check your payment.');
    }
    try {
      const payment = await service.handleSuccessRedirect(parsed.data.data);
      return payment.status === 'COMPLETE'
        ? page(res, 200, 'Payment received', 'You can return to BHET now.')
        : page(res, 200, 'Payment is being checked', 'Return to BHET to see its status.');
    } catch (err) {
      logger.warn({ err: { message: err.message, code: err.code } }, 'eSewa success redirect');
      return page(res, 400, 'Payment not confirmed', 'Return to BHET to check your payment.');
    }
  }),
);
esewaReturn.get('/failure', (req, res) =>
  page(res, 200, 'Payment not completed', 'Nothing was charged. Return to BHET to try again.'),
);

module.exports = { myPayments, myWallet, esewaReturn };
