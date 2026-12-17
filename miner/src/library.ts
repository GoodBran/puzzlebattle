// IndexedDB holds completed analyses separately from the game's active run.
// No PGNs, move histories or positions under analysis are persisted here.
import { summariseBosses, type BossGame } from './aggregate.ts';
import type { Puzzle } from './types.ts';

export type Limit = 20 | 50 | 100 | 'all';
export interface Profile {
  user: string;
  username: string;
  limit: Limit;
  updated: number;
  games: number;
  puzzles: number;
  finished: boolean;
  fullMonths: Map<string, number>;
}

type Result = BossGame & { puzzles: Puzzle[] };
type Legacy = { username: string; puzzles: Puzzle[] };

// A checkpoint includes the run's puzzles. Keep that snapshot small even for
// years of games. Each new load samples the entire saved collection afresh.
export const playableSize = 256;

function read<T>(request: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

let connection: Promise<IDBDatabase> | undefined;
function database() {
  if (!connection) {
    const request = indexedDB.open('blunder-dungeon-puzzles', 1);
    request.onupgradeneeded = () => {
      request.result.createObjectStore('players', { keyPath: 'user' });
      request.result.createObjectStore('games');
    };
    connection = read(request).then(db => {
      db.onversionchange = () => { db.close(); connection = undefined; };
      return db;
    }).catch(error => { connection = undefined; throw error; });
  }
  return connection;
}

export class Library {
  readonly ids = new Set<string>();
  private games: BossGame[] = [];
  private positions = new Set<string>();
  private deck: Puzzle[] = [];

  private constructor(private db: IDBDatabase, readonly profile: Profile) {}

  static async load(username: string, signal?: AbortSignal) {
    const db = await database();
    const user = username.toLowerCase();
    const saved: Profile | undefined = await read(db.transaction('players').objectStore('players').get(user));
    const library = new Library(db, saved ?? {
      user, username, limit: 20, games: 0, puzzles: 0, updated: 0, finished: false, fullMonths: new Map(),
    });
    // Keys are [lowercase username, game ID]. Read a bounded page of rows
    // at a time so a large history never needs to be deserialized in one go.
    let lower = [user];
    for (;;) {
      signal?.throwIfAborted();
      const range = IDBKeyRange.bound(lower, [user, []], true);
      const rows: Result[] = await read(db.transaction('games').objectStore('games').getAll(range, 250));
      for (const row of rows) library.include(row);
      if (rows.length < 250) break;
      lower = [user, rows[rows.length - 1].id];
    }
    return library;
  }

  private include({ id, color, result, openingFamily, puzzles }: Result) {
    this.ids.add(id);
    this.games.push({ id, color, result, openingFamily });
    for (const puzzle of puzzles) {
      const key = puzzle.fen.split(' ').slice(0, 4).join(' ');
      if (this.positions.has(key)) continue;
      this.positions.add(key);
      // Reservoir sampling gives every unique position an equal chance.
      const size = this.positions.size;
      const index = size <= playableSize ? size - 1 : Math.floor(Math.random() * size);
      if (index < playableSize) this.deck[index] = puzzle;
    }
    this.profile.games = this.ids.size;
    this.profile.puzzles = this.positions.size;
  }

  // Commit the result and the displayed count together, including games
  // without tactics. Interrupted games are the only ones that need a retry.
  private async save(rows: Result[]) {
    this.profile.updated = Date.now();
    const tx = this.db.transaction(['players', 'games'], 'readwrite');
    for (const row of rows) tx.objectStore('games').put(row, [this.profile.user, row.id]);
    tx.objectStore('players').put(this.profile);
    await new Promise<void>((resolve, reject) => {
      tx.oncomplete = () => resolve();
      tx.onabort = () => reject(tx.error);
    });
  }

  async record(game: BossGame, puzzles: Puzzle[]) {
    const { id, color, result, openingFamily } = game;
    const row = { id, color, result, openingFamily, puzzles };
    this.include(row);
    await this.save([row]);
  }

  async checkpoint(finished: boolean) {
    this.profile.finished = finished;
    await this.save([]);
  }

  pack() {
    return {
      username: this.profile.username,
      puzzles: this.deck,
      bosses: summariseBosses(this.games, this.deck),
    };
  }

  // Preserve a set selected in the previous version before the player
  // switches accounts or returns to the built-in puzzles.
  static async players(legacy?: Legacy): Promise<Profile[]> {
    const db = await database();
    const profiles: Profile[] = await read(db.transaction('players').objectStore('players').getAll());
    if (legacy?.username && legacy.puzzles?.length && !profiles.some(p => p.user === legacy.username.toLowerCase())) {
      const library = await Library.load(legacy.username);
      const rows = new Map<string, Result>();
      for (const puzzle of legacy.puzzles) {
        const { gameId: id, color, result, openingFamily } = puzzle;
        if (!rows.has(id)) rows.set(id, { id, color, result, openingFamily, puzzles: [] });
        rows.get(id)!.puzzles.push(puzzle);
      }
      for (const row of rows.values()) library.include(row);
      library.profile.finished = true;
      await library.save([...rows.values()]);
      profiles.push(library.profile);
    }
    return profiles.sort((a, b) => b.updated - a.updated);
  }
}
