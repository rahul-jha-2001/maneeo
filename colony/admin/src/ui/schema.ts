import { z } from "zod";

import { normalizePhone } from "../auth/phone";

export const required = z.string().trim().min(1, "errors.required");
export const phone = z
  .string()
  .refine((value) => normalizePhone(value) !== null, "errors.badPhone");
export const optionalPhone = z
  .string()
  .refine((value) => value === "" || normalizePhone(value) !== null, "errors.badPhone");

export const wholeNumber = (min: number, max: number, optional = false) =>
  z
    .string()
    .trim()
    .refine((value) => {
      if (value === "") return optional;
      const n = Number(value);
      return Number.isInteger(n) && n >= min && n <= max;
    }, `errors.badNumber|${min}|${max}`);

export const numberOrNull = (value: string) => (value === "" ? null : Number(value));
export const textOrNull = (value: string) => (value.trim() === "" ? null : value.trim());
