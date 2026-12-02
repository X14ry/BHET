'use strict';

module.exports = {
  root: true,
  env: {
    node: true,
    es2022: true,
  },
  parserOptions: {
    ecmaVersion: 2022,
    sourceType: 'script',
  },
  extends: ['eslint:recommended', 'prettier'],
  ignorePatterns: ['node_modules/', 'coverage/', 'uploads/', 'uploads-test/', 'public/admin/'],
  rules: {
    strict: ['error', 'global'],
    eqeqeq: ['error', 'always'],
    'no-var': 'error',
    'prefer-const': 'error',
    'no-console': 'error',
    'no-unused-vars': [
      'error',
      {
        argsIgnorePattern: '^_',
        varsIgnorePattern: '^_',
        ignoreRestSiblings: true,
        caughtErrors: 'none',
      },
    ],
  },
  overrides: [
    {
      // CLI scripts and startup config print directly to the terminal.
      files: ['db/**/*.js', 'scripts/**/*.js', 'src/config/env.js'],
      rules: { 'no-console': 'off' },
    },
    {
      files: ['tests/**/*.js'],
      env: { jest: true },
    },
  ],
};
