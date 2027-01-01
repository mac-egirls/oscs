// Verify that site/src/data/courses.ts and the .tex files in the repo agree.
// Needs Node >= 22.18 (imports TypeScript directly).
import { readdirSync } from "node:fs";
import { courses, departments } from "../site/src/data/courses.ts";

const root = new URL("../", import.meta.url);
const ignored = new Set(["site", "template", "scripts"]);

const onDisk = readdirSync(root, { withFileTypes: true })
  .filter((d) => d.isDirectory() && !d.name.startsWith(".") && !ignored.has(d.name))
  .flatMap((d) =>
    readdirSync(new URL(`${d.name}/`, root))
      .filter((f) => f.endsWith(".tex"))
      .map((f) => `${d.name}/${f}`),
  );
const registered = courses.flatMap((c) => c.sheets.map((s) => `${c.dir}/${s.pdf}.tex`));

const errors = [
  ...onDisk
    .filter((f) => !registered.includes(f))
    .map((f) => `${f} is not registered in site/src/data/courses.ts, so it won't appear on the site`),
  ...registered
    .filter((f) => !onDisk.includes(f))
    .map((f) => `site/src/data/courses.ts lists ${f}, which does not exist`),
  ...courses
    .filter((c) => !departments.some((d) => c.dir.startsWith(`${d.id}-`)))
    .map((c) => `${c.dir} has no matching department in site/src/data/courses.ts`),
];

// Release assets share one flat namespace, and GitHub renames ones with special characters.
const names = onDisk.map((f) => f.split("/")[1]);
for (const name of names.filter((n) => !/^[\w-]+\.tex$/.test(n))) {
  errors.push(`${name}: use only letters, digits, - and _ in filenames`);
}
for (const name of new Set(names.filter((n, i) => names.indexOf(n) !== i))) {
  errors.push(`${name} exists in more than one course; filenames must be unique`);
}

for (const e of errors) console.error(process.env.GITHUB_ACTIONS ? `::error::${e}` : `error: ${e}`);
if (errors.length) process.exit(1);
console.log(`${onDisk.length} sheets, all registered.`);
