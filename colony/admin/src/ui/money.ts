import { z } from "zod";

/** The server counts whole paise. People read and type rupees. */
export const rupees = (paise: number) =>
  new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    minimumFractionDigits: paise % 100 ? 2 : 0,
  }).format(paise / 100);

const PATTERN = /^\d{1,8}(\.\d{1,2})?$/;
const clean = (text: string) => text.replace(/[,\s₹]/g, "");

/** Worked out from the digits, never by multiplying fractions, so no paisa is lost. */
export function toPaise(text: string): number {
  const [whole = "0", part = ""] = clean(text).split(".");
  return Number(whole) * 100 + Number(part.padEnd(2, "0"));
}

export const money = z
  .string()
  .refine((v) => PATTERN.test(clean(v)) && toPaise(v) <= 1_000_000_000, "errors.badMoney");
export const positiveMoney = money.refine((v) => toPaise(v) > 0, "errors.badMoney");
export const paiseText = (paise: number) => (paise % 100 ? (paise / 100).toFixed(2) : `${paise / 100}`);
