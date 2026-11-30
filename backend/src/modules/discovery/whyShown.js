'use strict';

/**
 * "Why you're seeing this", built only from facts in the database: the
 * intentions, the actually shared interests and the cities. Nothing is
 * invented or ranked by a model.
 */

const INTENTION_LABEL = { FRIENDS: 'Friends', DATING: 'Dating' };
const MAX_NAMED_INTERESTS = 3;

function listNames(names) {
  if (names.length === 1) return names[0];
  const shown = names.slice(0, MAX_NAMED_INTERESTS);
  const rest = names.length - shown.length;
  if (rest > 0) return `${shown.join(', ')} and ${rest} more`;
  return `${shown.slice(0, -1).join(', ')} and ${shown.at(-1)}`;
}

/**
 * @param viewer     { intention, city }
 * @param filter     the viewer's intention filter (FRIENDS | DATING | ANY)
 * @param candidate  { intention, city }
 * @param shared     interest names both users chose
 */
function buildWhyShown({ viewer, filter, candidate, shared }) {
  const sentences = [];
  const theirs = INTENTION_LABEL[candidate.intention];

  if (candidate.intention === viewer.intention) {
    sentences.push(`You both chose ${theirs}.`);
  } else if (filter === 'ANY') {
    sentences.push(`They chose ${theirs}, and you are open to Friends and Dating.`);
  } else {
    sentences.push(`They chose ${theirs}, which matches your discovery filter.`);
  }

  if (shared.length > 0) sentences.push(`You share ${listNames(shared)}.`);
  if (viewer.city && viewer.city === candidate.city) {
    sentences.push(`You are both in ${candidate.city}.`);
  }
  return sentences.join(' ');
}

module.exports = { buildWhyShown };
