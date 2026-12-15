import { spawn, type ChildProcessWithoutNullStreams } from 'node:child_process';
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import type { EngineLine, Score } from './types.ts';

const require = createRequire(import.meta.url);

export interface AnalyseOptions {
  depth: number;
  multipv: number;
}

interface Job {
  fen: string;
  opts: AnalyseOptions;
  resolve: (lines: EngineLine[]) => void;
  reject: (err: Error) => void;
}

function spawnEngine(engine: string): ChildProcessWithoutNullStreams {
  if (fs.existsSync(engine) && !engine.endsWith('.js')) return spawn(engine, [], { stdio: 'pipe' });
  const sf = require('stockfish') as { findEngine: (flavour: string) => string };
  const file = engine.endsWith('.js') ? path.resolve(engine) : sf.findEngine(engine);
  return spawn(process.execPath, [file], { stdio: 'pipe' });
}

/**
 * One Stockfish process speaking UCI. `engine` is a stockfish.js flavour
 * ("single", "lite-single") or a path to a native binary.
 */
class Engine {
  private proc: ChildProcessWithoutNullStreams;
  private buffer = '';
  private waiting: ((line: string) => boolean) | null = null;
  private lines = new Map<number, EngineLine>();
  private dead = false;
  readonly ready: Promise<void>;

  constructor(engine: string) {
    const proc = spawnEngine(engine);
    this.proc = proc;
    this.proc.stdout.setEncoding('utf8');
    this.proc.stdout.on('data', (chunk: string) => this.onData(chunk));
    this.proc.on('exit', () => {
      this.dead = true;
    });
    this.ready = (async () => {
      await this.send('uci', (l) => l === 'uciok');
      proc.stdin.write('setoption name Hash value 32\n');
      await this.send('isready', (l) => l === 'readyok');
    })();
  }

  private onData(chunk: string) {
    this.buffer += chunk;
    let nl: number;
    while ((nl = this.buffer.indexOf('\n')) >= 0) {
      const line = this.buffer.slice(0, nl).trim();
      this.buffer = this.buffer.slice(nl + 1);
      if (line && this.waiting && this.waiting(line)) this.waiting = null;
    }
  }

  private send(cmd: string, until: (line: string) => boolean): Promise<void> {
    return new Promise((resolve) => {
      this.waiting = (line) => {
        if (until(line)) {
          resolve();
          return true;
        }
        return false;
      };
      this.proc.stdin.write(cmd + '\n');
    });
  }

  async analyse(fen: string, opts: AnalyseOptions): Promise<EngineLine[]> {
    if (this.dead) throw new Error('engine exited');
    await this.ready;
    this.lines.clear();
    this.proc.stdin.write(`setoption name MultiPV value ${opts.multipv}\n`);
    this.proc.stdin.write(`position fen ${fen}\n`);
    await new Promise<void>((resolve) => {
      this.waiting = (line) => {
        if (line.startsWith('info ') && line.includes(' pv ')) {
          const parsed = parseInfo(line);
          if (parsed) this.lines.set(parsed.multipv, parsed.line);
          return false;
        }
        if (line.startsWith('bestmove')) {
          resolve();
          return true;
        }
        return false;
      };
      this.proc.stdin.write(`go depth ${opts.depth}\n`);
    });
    return [...this.lines.entries()].sort((a, b) => a[0] - b[0]).map(([, l]) => l);
  }

  quit() {
    if (!this.dead) {
      this.proc.stdin.write('quit\n');
      setTimeout(() => this.proc.kill(), 500).unref();
    }
  }
}

export function parseInfo(line: string): { multipv: number; line: EngineLine } | null {
  const tokens = line.split(/\s+/);
  let depth = 0;
  let multipv = 1;
  let score: Score | null = null;
  let pv: string[] = [];
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (t === 'depth') depth = Number(tokens[++i]);
    else if (t === 'multipv') multipv = Number(tokens[++i]);
    else if (t === 'score') {
      const kind = tokens[++i];
      const value = Number(tokens[++i]);
      score = kind === 'mate' ? { mate: value } : { cp: value };
      if (tokens[i + 1] === 'lowerbound' || tokens[i + 1] === 'upperbound') return null;
    } else if (t === 'pv') {
      pv = tokens.slice(i + 1);
      break;
    }
  }
  if (!score || pv.length === 0) return null;
  return { multipv, line: { pv, score, depth } };
}

/** A pool of engines with a shared queue and an on-disk cache of results. */
export class EnginePool {
  private engines: Engine[] = [];
  private idle: Engine[] = [];
  private queue: Job[] = [];
  private cache = new Map<string, EngineLine[]>();
  private cacheFile?: string;
  analysed = 0;
  cacheHits = 0;

  constructor(size: number, engine: string, cacheFile?: string) {
    for (let i = 0; i < size; i++) {
      const e = new Engine(engine);
      this.engines.push(e);
      this.idle.push(e);
    }
    if (cacheFile) {
      this.cacheFile = cacheFile;
      if (fs.existsSync(cacheFile)) {
        for (const row of fs.readFileSync(cacheFile, 'utf8').split('\n')) {
          if (!row) continue;
          try {
            const { k, v } = JSON.parse(row) as { k: string; v: EngineLine[] };
            this.cache.set(k, v);
          } catch {
            // A half-written last line from an interrupted run: skip it.
          }
        }
      }
    }
  }

  analyse(fen: string, opts: AnalyseOptions): Promise<EngineLine[]> {
    const key = `${opts.depth}|${opts.multipv}|${fen}`;
    const hit = this.cache.get(key);
    if (hit) {
      this.cacheHits++;
      return Promise.resolve(hit);
    }
    return new Promise((resolve, reject) => {
      this.queue.push({
        fen,
        opts,
        resolve: (lines) => {
          this.cache.set(key, lines);
          if (this.cacheFile) fs.appendFileSync(this.cacheFile, JSON.stringify({ k: key, v: lines }) + '\n');
          resolve(lines);
        },
        reject,
      });
      this.pump();
    });
  }

  private pump() {
    while (this.idle.length && this.queue.length) {
      const engine = this.idle.pop()!;
      const job = this.queue.shift()!;
      engine
        .analyse(job.fen, job.opts)
        .then((lines) => {
          this.analysed++;
          job.resolve(lines);
        }, job.reject)
        .finally(() => {
          this.idle.push(engine);
          this.pump();
        });
    }
  }

  close() {
    for (const e of this.engines) e.quit();
  }
}
