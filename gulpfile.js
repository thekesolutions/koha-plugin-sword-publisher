const { series } = require("gulp");
const { exec } = require("child_process");
const util = require("util");
const execPromise = util.promisify(exec);

const fs = require("fs");
const dateTime = require("node-datetime");
const path = require("path");
const yaml = require("js-yaml");

const dt = dateTime.create();
const today = dt.format("Y-m-d");

const package_json = JSON.parse(fs.readFileSync("./package.json"));
const release_filename = `${package_json.name}-v${package_json.version}.kpz`;

const i18nDir = path.join("Koha", "Plugin", "Com", "Theke", "SWORDPublisher", "i18n");
const pm_file_path_dist = path.join("dist", "Koha", "Plugin", "Com", "Theke", "SWORDPublisher.pm");

console.log(release_filename);

/**
 * Sync translation files against en.yaml (source of truth).
 *
 * For each non-English YAML file in i18n/:
 *   - Adds new keys from en.yaml (value prefixed with __UNTRANSLATED__ )
 *   - Removes keys that no longer exist in en.yaml
 *   - Preserves existing translations
 *
 * Usage:  gulp i18n-sync
 */
function syncKeys(source, target) {
  const result = {};
  for (const key of Object.keys(source)) {
    if (typeof source[key] === "object" && source[key] !== null && !Array.isArray(source[key])) {
      result[key] = syncKeys(source[key], target[key] || {});
    } else if (target.hasOwnProperty(key)) {
      result[key] = target[key];
    } else {
      result[key] = "__UNTRANSLATED__ " + source[key];
    }
  }
  return result;
}

async function i18nSync() {
  const enFile = path.join(i18nDir, "en.yaml");
  const en = yaml.load(fs.readFileSync(enFile, "utf8"));

  const files = fs.readdirSync(i18nDir).filter(f => f.endsWith(".yaml") && f !== "en.yaml");

  for (const file of files) {
    const filePath = path.join(i18nDir, file);
    const existing = yaml.load(fs.readFileSync(filePath, "utf8")) || {};
    const synced = syncKeys(en, existing);
    fs.writeFileSync(filePath, "---\n" + yaml.dump(synced, { lineWidth: -1, quotingType: '"', forceQuotes: false }));
    console.log(`Synced: ${file}`);
  }

  if (files.length === 0) {
    console.log("No translation files to sync (only en.yaml found).");
  }
}

async function build() {
  await execPromise("mkdir -p dist");
  await execPromise("cp -r Koha dist/.");
  await execPromise(`sed -i "s/1970-01-01/${today}/g" ${pm_file_path_dist}`);
  await execPromise(`cd dist && zip -r ../${release_filename} ./Koha`);
  await execPromise("rm -rf dist");
}

exports.build = build;
exports["i18n-sync"] = i18nSync;
