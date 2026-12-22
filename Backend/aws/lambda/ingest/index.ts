// Runs an ingest function (Backend/supabase/functions) on Lambda, unchanged.
// 'ingest-function' is that function's file; lib/ingest-stack.ts bundles one
// Lambda per function. This stands in for the two parts of Deno they use, turns a scheduled event
// into the request they expect, and stores set pictures in S3.
//
// Event: { "query": "lang=en&recent=3" }. A nightly run that works through a
// list in slots adds { "time": "<aws.scheduler.scheduled-time>", "slot":
// { "param": "offset", "startHour": 7, "step": 25 } }: slot n (5 minutes
// each, from startHour UTC) asks for offset=n*25.
import { randomUUID } from 'node:crypto';
import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { GetParameterCommand, SSMClient } from '@aws-sdk/client-ssm';

export interface IngestEvent {
  readonly query?: string;
  readonly time?: string;
  readonly slot?: { readonly param: string; readonly startHour: number; readonly step: number };
}

type Handler = (request: Request) => Promise<Response>;

const SLOT_MINUTES = 5;

/** The request's query: the event's own, plus the slot this scheduled time falls in. */
export function queryFor(event: IngestEvent): string {
  const params = new URLSearchParams(event.query ?? '');
  if (event.slot) {
    const at = new Date(event.time ?? NaN);
    if (Number.isNaN(at.getTime())) throw new Error(`slot needs a time, got ${event.time}`);
    const minutes = (at.getUTCHours() - event.slot.startHour) * 60 + at.getUTCMinutes();
    if (minutes < 0) throw new Error(`${event.time} is before the first slot`);
    params.set(event.slot.param, String(Math.floor(minutes / SLOT_MINUTES) * event.slot.step));
  }
  return params.toString();
}

/** The function registers its handler with Deno.serve when it is imported. */
async function load(): Promise<Handler> {
  // The server's token for writing to the database (server/setup.sh).
  const parameter = await new SSMClient({}).send(
    new GetParameterCommand({ Name: process.env.SERVICE_TOKEN_PARAMETER, WithDecryption: true }),
  );
  process.env.SUPABASE_SERVICE_ROLE_KEY = parameter.Parameter?.Value;
  process.env.INGEST_TOKEN = randomUUID(); // the function's own door; only this file knocks

  let handler: Handler | undefined;
  Object.assign(globalThis, {
    Deno: { env: { get: (key: string) => process.env[key] }, serve: (h: Handler) => { handler = h; } },
    storePublicFile,
  });
  await import('ingest-function');
  if (!handler) throw new Error('the function registered no handler');
  return handler;
}

/** Puts a file where Caddy serves /storage/v1/object/public/<bucket>/<path>. */
async function storePublicFile(bucket: string, path: string, body: Uint8Array, contentType: string): Promise<void> {
  await new S3Client({}).send(new PutObjectCommand({
    Bucket: process.env.PUBLIC_FILES_BUCKET, Key: `${bucket}/${path}`, Body: body,
    ContentType: contentType, CacheControl: 'public, max-age=31536000',
  }));
}

let loaded: Promise<Handler> | undefined;

export async function handler(event: IngestEvent): Promise<unknown> {
  loaded ??= load();
  const run = await loaded.catch((error) => {
    loaded = undefined;
    throw error;
  });
  const response = await run(new Request(`https://lambda/?${queryFor(event)}`, {
    method: 'POST', headers: { authorization: `Bearer ${process.env.INGEST_TOKEN}` },
  }));
  const text = await response.text();
  console.log(text.slice(0, 20_000));
  if (!response.ok) throw new Error(`${response.status}: ${text.slice(0, 500)}`);
  return JSON.parse(text);
}
