# GUT integration provenance

This project vendors the official GUT release **v9.7.1** for the approved Godot **4.7.x** line. The release metadata identifies `godot_4_7` as its target commit/branch; v9.7.1 is the current 4.7.x patch release and contains upstream bug fixes.

- Upstream project: https://github.com/bitwes/Gut
- Exact release: https://github.com/bitwes/Gut/releases/tag/v9.7.1
- Official source archive used: https://github.com/bitwes/Gut/archive/refs/tags/v9.7.1.zip
- Downloaded archive SHA-256: `14969aa46adc84aa08cdd21b9f6d1a64addd92ae60b36f02d0521ed305aa4086`
- Vendored path: `addons/gut/`
- Version recorded by upstream: `addons/gut/plugin.cfg` = `9.7.1`
- License: MIT; complete upstream notice retained at `addons/gut/LICENSE.md`
- Additional bundled font notice: `addons/gut/fonts/OFL.txt` (SIL Open Font License)

No plugin activation was added to `project.godot`; the integration is exercised through GUT's documented headless CLI entry point. No CI, web server, paid API, protected asset, or third-party repository change is used.

## Local verification

Godot: `4.7.2.stable.official.ed1daf0bf`

```text
godot --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://tests/gut -gprefix=test_ -gexit -glog=1 -gdisable_colors
```

The command discovers `tests/gut/test_*.gd` and runs unit, integration, and scene smoke coverage. The integrated run passed 3 tests with 19 assertions after the localization resources were registered correctly.
