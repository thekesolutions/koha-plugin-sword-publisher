const { dest, series, src } = require('gulp');

const fs = require('fs');
const run = require('gulp-run');
const dateTime = require('node-datetime');
const path = require('path');

const dt = dateTime.create();
const today = dt.format('Y-m-d');

const package_json = JSON.parse(fs.readFileSync('./package.json'));
const release_filename = `${package_json.name}-v${package_json.version}.kpz`;

const pm_name = 'SWORDPublisher';
const pm_file = pm_name + '.pm';
const pm_file_path = path.join('Koha', 'Plugin', 'Com', 'Theke');
const pm_file_path_full = path.join(pm_file_path, pm_file);
const pm_file_path_dist = path.join('dist', pm_file_path);
const pm_file_path_full_dist = path.join(pm_file_path_dist, pm_file);

console.log(release_filename);

function build() {
    return run(`
        mkdir dist ;
        cp -r Koha dist/. ;
        sed -i -e "s/{VERSION}/${package_json.version}/g" ${pm_file_path_full_dist} ;
        sed -i -e "s/2026-03-18/${today}/g" ${pm_file_path_full_dist} ;
        cd dist ;
        zip -r ../${release_filename} ./Koha ;
        cd .. ;
        rm -rf dist ;
    `).exec();
};

exports.build = build;
