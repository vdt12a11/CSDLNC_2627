import { resolveDbMode } from '../utils/queryTimer.js';

export function attachDbMode(req, res, next) {
  req.dbMode = resolveDbMode(req);
  res.setHeader('X-DB-Mode', req.dbMode);
  next();
}
