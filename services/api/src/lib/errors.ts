import { Response } from "express";

export class AppError extends Error {
  constructor(
    public status: number,
    public code: string,
    message: string,
  ) {
    super(message);
    this.name = "AppError";
  }
}

export function sendError(res: Response, err: unknown) {
  if (err instanceof AppError) {
    return res.status(err.status).json({
      error: { code: err.code, message: err.message },
    });
  }

  if (err && typeof err === "object" && "name" in err && (err as { name: string }).name === "ZodError") {
    const zodErr = err as { errors?: Array<{ path: (string | number)[]; message: string }> };
    return res.status(422).json({
      error: {
        code: "validation_error",
        message: "Invalid request",
        details: zodErr.errors?.map((e) => ({
          path: e.path.join("."),
          message: e.message,
        })),
      },
    });
  }

  console.error(err);
  return res.status(500).json({
    error: { code: "internal_error", message: "Internal server error" },
  });
}
