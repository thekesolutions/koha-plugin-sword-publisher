# Changelog

## [Unreleased]

### Fixed
- Deposits with files failed on DSpace 8.0+ with HTTP 405 ("This server does not support RFC2387 Multipart uploads"): the package is now sent as a SWORDv2 binary deposit, which works on every DSpace version (#33)
- Publish returns 502 with the repository's error message when the deposit is rejected or the repository cannot be reached, instead of a generic 500 (#33)
- Language of mapped metadata fields is kept in the METS package (#33)
- Files with non-ASCII names (e.g. `informe-gestión.pdf`) made DSpace reject the package ("invalid CEN header" / "Invalid UTF-8 middle byte"): zip entry names are now stored as UTF-8 (#33)
- Mapped `dc.title` / `dc.description.abstract` fields are no longer dropped from the METS package when the Atom entry has no title/summary (#33)
- Metadata-only deposits are sent UTF-8 encoded (#33)

## [2.1.0] - 2026-04-24

### Added
- DSpace community/collection hierarchy tree via REST API for dspace targets (#32)
- Search filter for collection selection across all target types (#32)

### Changed
- Restyle collection tree with proper indentation, tree lines, and expand/collapse toggles (#32)

## [2.0.0] - 2026-04-24

### Added
- i18n translation framework with YAML-based translation files (#31)
- `get_strings()` method for language detection and string loading
- `gulp i18n-sync` task for synchronizing translation files
- Spanish (es-ES) translation

## [1.1.1] - 2026-04-01

### Fixed
- Fix plugin author and converter plugin name encoding in configure page (#30)

## [1.1.0] - 2026-04-01

### Changed
- Configure page targets table now uses server-side kohaTable via the plugin API (#29)

## [1.0.11] - 2026-04-01

### Fixed
- Improve error reporting for failed SWORD deposits (#28)

## [1.0.10] - 2026-04-01

### Fixed
- METS XML contains invalid UTF-8 when MARC record has multi-byte characters (#27)

## [1.0.9] - 2026-04-01

### Fixed
- METS SIP missing PROFILE and OBJID attributes causes deposit failure on DSpace 7 (#26)

## [1.0.7] - 2026-04-01

### Fixed
- Validate encryption key round-trip before storing target passwords (#24)
- Subroutine redefined warnings on plugin load due to double module loading (#25)

## [1.0.6] - 2026-03-31

### Fixed
- Double-encoded attribute_mapping when converter plugin is selected
- Handle missing targets table in configure page

## [1.0.5] - 2026-03-31

### Fixed
- GetPlugins returns a list, not an arrayref

## [1.0.4] - 2026-03-31

### Fixed
- Guard against non-arrayref return from GetPlugins

## [1.0.3] - 2026-03-31

### Added
- File bundle step in publish wizard: upload, review, and remove files before depositing (#21)
- Converter plugin support: targets can use a dedicated plugin instead of JSON mapping (#22)
- Validate that attribute mapping and converter plugin are mutually exclusive (#23)
- Project context file for AI-assisted development (#20)

## [1.0.2] - 2026-03-31

### Changed
- Switch metadata mapping from Dublin Core (`dcterms:*`) to DSpace DIM field notation (`dc.element.qualifier`) (#17)
- METSDSpaceSIP packager now reads DIM field paths from the Atom entry instead of a hardcoded mapping (#17)
- Lazy-load packager subclasses via Module::Load (#17)
- Include request URL in SWORD deposit error messages (#17)

### Removed
- SimpleZip packaging format and `Packager::SimpleZip` class (#17)
- `default_packaging` column from targets table (#18)

### Fixed
- Duplicate `dc.title` and `dc.contributor.author` in DSpace deposits (#19)
- Trailing colons from MARC ISBD punctuation not stripped from metadata values (#19)

## [1.0.1] - 2026-03-23

### Added
- Metadata preview step in publish wizard (#7)
- DSpace METS SIP packaging format via Packager subclasses (#15)
- Add URL to catalog record after deposit (#12)
- Close/cancel buttons in publish wizard footer (#16)
- Dropdown endpoint for target selection in wizard
- `npm version` workflow with preversion hook

### Changed
- Follow Koha REST API patterns: render_resource_not_found, objects->search, etc. (#13)
- Replace free-text packaging field with dropdown (#15)
- Make default_packaging an ENUM column (#15)
- Use Koha::Object classes for deposits (#13)
- Use sentence case for all UI labels
- Use https for GNU license URLs
- Rename targets PK from id to target_id

### Fixed
- Multipart deposit to DSpace: form-data disposition, upload flattening (#14)
- METS DIM container element (dim:dim not dim:field) (#15)
- Modal footer styling to match Koha conventions (#16)
- Continue button incorrectly showing on upload step (#7)
- Build: use sed instead of perl in gulpfile for container compatibility

## [1.0.0] - 2026-03-22

### Added
- Initial plugin scaffold
- Configuration page for managing SWORD targets (DSpace, Omeka, EPrints, etc.)
- Configurable MARC-to-Dublin Core attribute mapping per target
- "Publish" button on bibliographic record detail page
- Modal wizard: target selection → collection browsing → file upload & deposit
- SWORDv2 client: service document parsing and multipart deposit
- REST API endpoints: list targets, fetch collections, publish
- Default MARC-to-DC metadata mapping (245a, 100a, 700a, 520a, 260b, 260c, 650a, etc.)
- Credential encryption for stored passwords (#3)
- Test connection button on configuration page (#4)
- Deposit history tracking (#2)
- Sub-collection browsing (#1)
- Database-backed target storage (#11)
- Basic load test (#10)
