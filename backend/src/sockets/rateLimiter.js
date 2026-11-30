'use strict';

/**
 * Sliding-window limiter for one socket: at most `count` events per
 * `windowMs`. Kept on the socket, so it disappears when the socket does.
 */
function createSlidingWindow({ count, windowMs }, now = () => Date.now()) {
  const timestamps = [];
  return function allow() {
    const current = now();
    while (timestamps.length > 0 && current - timestamps[0] >= windowMs) timestamps.shift();
    if (timestamps.length >= count) return false;
    timestamps.push(current);
    return true;
  };
}

module.exports = { createSlidingWindow };
