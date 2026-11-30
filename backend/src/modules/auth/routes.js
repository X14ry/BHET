'use strict';

/** /api/v1/auth/* */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const { requireAuth } = require('../../middleware/auth');
const { loginLimiter, otpCheckLimiter, otpSendLimiter } = require('../../middleware/rateLimit');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.post('/register', validate({ body: schema.register }), asyncHandler(controller.register));

router.post(
  '/verify-email',
  otpCheckLimiter,
  validate({ body: schema.verifyEmail }),
  asyncHandler(controller.verifyEmail),
);

router.post(
  '/resend-otp',
  otpSendLimiter,
  validate({ body: schema.resendOtp }),
  asyncHandler(controller.resendOtp),
);

router.post(
  '/login',
  loginLimiter,
  validate({ body: schema.login }),
  asyncHandler(controller.login),
);

router.post('/refresh', validate({ body: schema.refresh }), asyncHandler(controller.refresh));

router.post('/logout', validate({ body: schema.logout }), asyncHandler(controller.logout));

router.post(
  '/forgot-password',
  otpSendLimiter,
  validate({ body: schema.forgotPassword }),
  asyncHandler(controller.forgotPassword),
);

router.post(
  '/reset-password',
  otpCheckLimiter,
  validate({ body: schema.resetPassword }),
  asyncHandler(controller.resetPassword),
);

router.post(
  '/change-password',
  requireAuth,
  validate({ body: schema.changePassword }),
  asyncHandler(controller.changePassword),
);

module.exports = router;
