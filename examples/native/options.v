module main

import gg

const viewer_usage = 'Usage: native [--filter nearest|linear]'

fn display_filter(args []string) !gg.TextureFilter {
	if args.len == 0 {
		return .nearest
	}
	if args.len == 2 && args[0] == '--filter' {
		match args[1] {
			'nearest' { return .nearest }
			'linear' { return .linear }
			else {}
		}
	}
	return error(viewer_usage)
}

fn viewer_title(filter gg.TextureFilter) string {
	return 'V3D · W/S move · A/D turn · Q/E strafe · N/P altitude · J/K tilt · Space animate · F filter (${filter})'
}
