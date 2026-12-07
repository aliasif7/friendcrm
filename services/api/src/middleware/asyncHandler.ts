import { NextFunction, Request, RequestHandler, Response } from "express";
import { sendError } from "../lib/errors";

export function asyncHandler(
  fn: (req: Request, res: Response, next: NextFunction) => Promise<unknown>,
): RequestHandler {
  return (req, res, next) => {
    Promise.resolve(fn(req, res, next)).catch((err) => sendError(res, err));
  };
}
