// Run from the upstream workspace so the selectors match the bundles being installed.
import { existsSync, readFileSync, readdirSync, realpathSync } from "node:fs";
import path from "node:path";
import { selectCliRuntimeExternalDependencies } from "./scripts/lib/cli-external-packages.ts";
import { selectDesktopRuntimeExternalDependencies } from "./scripts/lib/desktop-external-packages.ts";

const store = path.resolve("node_modules/.pnpm");
const files = new Set();

function packageLinks(directory) {
  const links = [];
  for (const entry of readdirSync(directory, { withFileTypes: true })) {
    const name = path.join(directory, entry.name);
    if (entry.isSymbolicLink()) links.push(name);
    else if (entry.isDirectory() && entry.name.startsWith("@")) links.push(...packageLinks(name));
  }
  return links;
}

function storeEntry(link) {
  const target = realpathSync(link);
  if (!target.startsWith(store + path.sep)) {
    throw new Error(`Expected a pnpm package at ${link}, found ${target}`);
  }
  return path.join("node_modules/.pnpm", path.relative(store, target).split(path.sep)[0]);
}

// Each virtual-store entry contains the package and pnpm's links to its exact
// dependencies, including installed native optional dependencies and peers.
function includePackage(link) {
  const entry = storeEntry(link);
  if (files.has(entry)) return;
  files.add(entry);
  for (const dependency of packageLinks(path.join(entry, "node_modules"))) {
    includePackage(dependency);
  }
}

for (const app of process.argv.slice(2)) {
  const dir = path.join("apps", app);
  const { dependencies } = JSON.parse(readFileSync(path.join(dir, "package.json"), "utf8"));
  const select = app === "desktop"
    ? selectDesktopRuntimeExternalDependencies
    : selectCliRuntimeExternalDependencies;
  for (const name of Object.keys(select(dependencies))) {
    const link = path.join(dir, "node_modules", name);
    files.add(link);
    includePackage(link);
  }
}

// Keep pnpm's hoisted aliases for the selected packages, including the Cursor SDK helpers.
for (const dir of ["node_modules", "node_modules/.pnpm/node_modules"]) {
  if (!existsSync(dir)) continue;
  for (const link of packageLinks(dir)) {
    if (!existsSync(link)) continue;
    const target = realpathSync(link);
    if (target.startsWith(store + path.sep) && files.has(storeEntry(link))) files.add(link);
  }
}

for (const file of files) process.stdout.write(file + "\0");
