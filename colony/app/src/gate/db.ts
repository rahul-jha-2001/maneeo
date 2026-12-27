export type SqlValue = string | number | null;

/** What a SQLite library has to offer. The app uses expo-sqlite, the tests node:sqlite. */
export type SqlDriver = {
  exec: (sql: string) => Promise<void>;
  run: (sql: string, params: SqlValue[]) => Promise<void>;
  all: <T>(sql: string, params: SqlValue[]) => Promise<T[]>;
};

export type Tx = {
  run: (sql: string, ...params: SqlValue[]) => Promise<void>;
  all: <T>(sql: string, ...params: SqlValue[]) => Promise<T[]>;
  first: <T>(sql: string, ...params: SqlValue[]) => Promise<T | null>;
};

export type Db = {
  /** Everything inside is saved together or not at all. Transactions never overlap. */
  transaction: <T>(work: (tx: Tx) => Promise<T>) => Promise<T>;
};

const SCHEMA = `
  CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS outbox (
    pos INTEGER PRIMARY KEY AUTOINCREMENT,
    type TEXT NOT NULL,
    id TEXT NOT NULL,
    visit_id TEXT,
    payload TEXT NOT NULL,
    UNIQUE (type, id)
  );
  CREATE TABLE IF NOT EXISTS rejected (
    pos INTEGER PRIMARY KEY AUTOINCREMENT,
    type TEXT NOT NULL,
    id TEXT NOT NULL,
    payload TEXT NOT NULL,
    code TEXT NOT NULL,
    label TEXT NOT NULL,
    at TEXT NOT NULL
  );
  CREATE TABLE IF NOT EXISTS visits (id TEXT PRIMARY KEY, data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS photos (visit_id TEXT PRIMARY KEY, uri TEXT NOT NULL);
`;

export async function openDb(driver: SqlDriver): Promise<Db> {
  // FULL: an entry must survive the phone losing power just after it was saved.
  await driver.exec("PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL;");
  await driver.exec(SCHEMA);
  const tx: Tx = {
    run: (sql, ...params) => driver.run(sql, params),
    all: (sql, ...params) => driver.all(sql, params),
    first: async <T>(sql: string, ...params: SqlValue[]) =>
      (await driver.all<T>(sql, params))[0] ?? null,
  };
  let queue: Promise<unknown> = Promise.resolve();
  return {
    transaction<T>(work: (t: Tx) => Promise<T>): Promise<T> {
      const result = queue.then(async () => {
        await driver.exec("BEGIN IMMEDIATE");
        try {
          const value = await work(tx);
          await driver.exec("COMMIT");
          return value;
        } catch (error) {
          await driver.exec("ROLLBACK").catch(() => undefined);
          throw error;
        }
      });
      queue = result.catch(() => undefined);
      return result;
    },
  };
}
