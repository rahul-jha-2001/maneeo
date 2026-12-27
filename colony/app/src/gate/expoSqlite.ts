import { openDatabaseAsync } from "expo-sqlite";

import { openDb } from "./db";

export async function openGateDb() {
  const database = await openDatabaseAsync("gate.db");
  return openDb({
    exec: (sql) => database.execAsync(sql),
    run: async (sql, params) => {
      await database.runAsync(sql, params);
    },
    all: <T>(sql: string, params: (string | number | null)[]) => database.getAllAsync<T>(sql, params),
  });
}
