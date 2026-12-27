import type { DatabaseSync as Database } from "node:sqlite";

import { openDb, type SqlDriver } from "../../src/gate/db";

// Jest's resolver does not know node:sqlite, so ask Node directly.
const { DatabaseSync } = process.getBuiltinModule("node:sqlite");

export class Crash extends Error {}

/**
 * A real SQLite. ``failAt`` kills the "process" just before that statement: the connection is
 * closed with whatever was not committed, as when the app dies.
 */
export function sqliteDriver(path = ":memory:", failAt?: number) {
  const database: Database = new DatabaseSync(path);
  let count = 0;
  let dead = false;
  const step = () => {
    if (dead) throw new Crash();
    count += 1;
    if (count === failAt) {
      dead = true;
      database.close();
      throw new Crash();
    }
  };
  const driver: SqlDriver = {
    async exec(sql) {
      step();
      database.exec(sql);
    },
    async run(sql, params) {
      step();
      database.prepare(sql).run(...params);
    },
    async all<T>(sql: string, params: (string | number | null)[]) {
      step();
      return database.prepare(sql).all(...params) as T[];
    },
  };
  return { driver, statements: () => count, close: () => dead || database.close() };
}

export const memoryDb = () => openDb(sqliteDriver().driver);
