const { series } = require("gulp");
const { exec } = require("child_process");
const util = require("util");
const execPromise = util.promisify(exec);

const fs = require("fs");
const dateTime = require("node-datetime");
const path = require("path");

const dt = dateTime.create();
const today = dt.format("Y-m-d");

const package_json = JSON.parse(fs.readFileSync("./package.json"));
const release_filename = `${package_json.name}-v${package_json.version}.kpz`;

const pm_file_path_dist = path.join("dist", "Koha", "Plugin", "Com", "Theke", "SWORDPublisher.pm");

console.log(release_filename);

async function build() {
  await execPromise("mkdir -p dist");
  await execPromise("cp -r Koha dist/.");
  await execPromise(`perl -pi -e "s/1970-01-01/${today}/g" ${pm_file_path_dist}`);
  await execPromise(`cd dist && zip -r ../${release_filename} ./Koha`);
  await execPromise("rm -rf dist");
}

exports.build = build;
