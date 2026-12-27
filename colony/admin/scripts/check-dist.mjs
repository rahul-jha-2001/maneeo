// Fails the build if any trace of the development login reached the output.
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";

const files = readdirSync("dist", { recursive: true }).filter((name) => /\.(js|html)$/.test(name));
const bad = files.filter((name) => readFileSync(join("dist", name), "utf8").includes("fake-token"));
if (files.length === 0 || bad.length > 0) {
  console.error(`check-dist failed: ${bad.join(", ") || "no built files found"}`);
  process.exit(1);
}
console.log(`check-dist: no development login in ${files.length} built files`);
