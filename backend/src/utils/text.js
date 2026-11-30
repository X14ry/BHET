'use strict';

/**
 * Plain-text cleaning for user-written text (bios, chat messages). Text is
 * stored and returned as plain text; clients must render it as text, never
 * as HTML.
 *
 * Removes control characters (except newline), bidirectional override
 * characters (used to make text display differently from what it is) and
 * zero-width characters; normalises line endings; allows at most one blank
 * line in a row; trims.
 */
// Matching these characters is the purpose of the patterns below.
/* eslint-disable no-control-regex */
const CONTROL = /[\u0000-\u0009\u000B-\u001F\u007F-\u009F]/g;
const BIDI_AND_ZERO_WIDTH = /[\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]/g;
/* eslint-enable no-control-regex */

function cleanText(value) {
  return value
    .replace(/\r\n?/g, '\n')
    .replace(CONTROL, '')
    .replace(BIDI_AND_ZERO_WIDTH, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

/** Length in Unicode code points (what MySQL VARCHAR counts), so an emoji is 1, not 2. */
function codePointLength(value) {
  return [...value].length;
}

module.exports = { cleanText, codePointLength };
