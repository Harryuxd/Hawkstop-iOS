#!/usr/bin/env node
// Issues (or replaces) an organization's posting code, or revokes it. Only the code's SHA-256 hash reaches D1;
// the code itself is printed once for the organization's team. Issue a fresh code when execs change.
//
//   node scripts/issue-organizer-code.mjs arts-council-waterloo            local dev database
//   node scripts/issue-organizer-code.mjs arts-council-waterloo --remote   production
//   node scripts/issue-organizer-code.mjs arts-council-waterloo --revoke --remote
import { createHash, randomInt } from "node:crypto";
import { execFileSync } from "node:child_process";

const args = process.argv.slice(2);
const organizerID = args.find((arg) => !arg.startsWith("--"));
const remote = args.includes("--remote");
const revoke = args.includes("--revoke");
if (!organizerID || !/^[a-z0-9-]{1,80}$/.test(organizerID)) {
  console.error("Usage: node scripts/issue-organizer-code.mjs <organizer-id> [--remote] [--revoke]");
  process.exit(1);
}

// No 0/O or 1/I/L, so codes read cleanly over a group chat or a whiteboard.
const ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";
const group = () => Array.from({ length: 4 }, () => ALPHABET[randomInt(ALPHABET.length)]).join("");
const code = `${group()}-${group()}-${group()}`;
const hash = createHash("sha256").update(code).digest("hex");

const sql = revoke
  ? `DELETE FROM organizer_access WHERE organizer_id = '${organizerID}';`
  : `INSERT INTO organizer_access (organizer_id, code_hash, updated_at) VALUES ('${organizerID}', '${hash}', ${Date.now()})
     ON CONFLICT(organizer_id) DO UPDATE SET code_hash = excluded.code_hash, updated_at = excluded.updated_at;`;
execFileSync("npx", ["wrangler", "d1", "execute", "hawkstop-saves", remote ? "--remote" : "--local", "--command", sql], { stdio: "inherit" });

console.log(revoke ? `\nRevoked posting access for ${organizerID}.` : `\nPosting code for ${organizerID}:\n\n    ${code}\n\nShare it only with the organization's team. Running this again replaces it.`);
