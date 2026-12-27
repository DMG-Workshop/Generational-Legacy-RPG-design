## The build this is: one version for the About panel, an error report, the Windows file and the Android, Mac and Linux programs.
## `application/config/version` in project.godot is the base version (0.1.0). A build made by GitHub has it stamped by
## tools/stamp_version.gd with the run's number (0.2.0+57, or 0.1.0-dev+57 outside a release) and the commit it was made from
## (`application/config/commit`), so any two builds can be told apart. A run from source, and a program exported by hand, have no
## commit there and say what they are. No UI.
class_name GameVersion
extends RefCounted

const VERSION := "application/config/version"
const COMMIT := "application/config/commit"


static func number() -> String:
	return str(ProjectSettings.get_setting(VERSION, ""))


## The commit the build was made from, short, or "" when it was not stamped.
static func commit() -> String:
	return str(ProjectSettings.get_setting(COMMIT, ""))


## The version as the player and a report read it: "0.2.0+57 (351ab1d)", "0.1.0 (run from source)", "0.1.0 (own build)".
static func text() -> String:
	return words(number(), commit(), OS.has_feature("editor"))


static func words(version: String, from_commit: String, source: bool) -> String:
	var kind := "version_build" if from_commit != "" else ("version_source" if source else "version_own")
	return GameProduct.text(kind).replace("{version}", version).replace("{commit}", from_commit)


## The name and the version, for a log's first line.
static func line() -> String:
	return "%s %s" % [GameProduct.game_name(), text()]
