# Changelog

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
