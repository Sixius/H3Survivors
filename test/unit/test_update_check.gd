extends GutTest
## The answer is read without going online: only a newer, well-formed version counts.


func test_newer_version_is_found() -> void:
	assert_eq(UpdateCheck.newer_in('{"version": "0.5.16", "url": "https://example.com/p"}', "0.5.15"),
			["0.5.16", "https://example.com/p"])
	assert_eq(UpdateCheck.newer_in('{"version": "0.6.0"}', "0.5.15"), ["0.6.0", ""])


func test_same_or_older_is_not() -> void:
	assert_eq(UpdateCheck.newer_in('{"version": "0.5.15"}', "0.5.15"), [])
	assert_eq(UpdateCheck.newer_in('{"version": "0.5.9"}', "0.5.15"), [])


func test_bad_files_and_links_are_passed_over() -> void:
	assert_eq(UpdateCheck.newer_in("not json", "0.5.15"), [])
	assert_eq(UpdateCheck.newer_in('{"version": "soon"}', "0.5.15"), [])
	assert_eq(UpdateCheck.newer_in('{"version": "0.6.0", "url": "file:///C:/x.exe"}', "0.5.15"), ["0.6.0", ""])


func test_github_release_is_read() -> void:
	# GitHub's release also carries "url", its API address, which is not the page to open.
	var release := '{"tag_name": "beta-0.5.16", "url": "https://api.github.com/repos/Sixius/H3Survivors/releases/1", "html_url": "https://github.com/Sixius/H3Survivors/releases/tag/beta-0.5.16", "draft": false}'
	assert_eq(UpdateCheck.newer_in(release, "0.5.15"),
			["0.5.16", "https://github.com/Sixius/H3Survivors/releases/tag/beta-0.5.16"])
	assert_eq(UpdateCheck.newer_in('{"tag_name": "v0.6.0"}', "0.5.15"), ["0.6.0", ""])
	assert_eq(UpdateCheck.newer_in('{"tag_name": "beta-0.5.15"}', "0.5.15"), [])
	assert_eq(UpdateCheck.newer_in('{"tag_name": "beta"}', "0.5.15"), [])
	assert_eq(UpdateCheck.newer_in('{"message": "Not Found"}', "0.5.15"), [])


func test_settings_start_off_and_unasked() -> void:
	var defaults := Settings.default_values()
	assert_false(defaults.get("check_updates", true), "update checks start off")
	assert_false(defaults.get("check_updates_asked", true), "the question starts unasked")


func after_each() -> void:
	GameFolder.playtest = false


func test_the_playtest_asks_its_own_address() -> void:
	var stable := UpdateCheck.version_url()
	assert_true(UpdateCheck.can_check())
	GameFolder.playtest = true
	assert_true(UpdateCheck.can_check(), "the playtest checks too")
	assert_ne(UpdateCheck.version_url(), stable, "but not where the stable game looks")
	assert_ne(OptionsData.state("check_updates"), OptionsData.HIDDEN, "and has the switch")


func test_the_playtest_hears_only_of_newer_playtests() -> void:
	var releases := """[
		{"tag_name": "beta-0.9.0", "html_url": "https://example.com/beta", "prerelease": false},
		{"tag_name": "playtest-0.6.0.9", "html_url": "https://example.com/9", "prerelease": true},
		{"tag_name": "playtest-0.6.0.14", "html_url": "https://example.com/14", "prerelease": true},
		{"tag_name": "playtest-0.6.0.15", "html_url": "https://example.com/15", "draft": true},
		{"tag_name": "playtest-soon"}, "junk"]"""
	assert_eq(UpdateCheck.newer_in(releases, "0.5.20"), [], "the stable game never hears of a playtest")
	GameFolder.playtest = true
	assert_eq(UpdateCheck.newer_in(releases, "0.6.0.13"), ["0.6.0.14", "https://example.com/14"],
			"the newest playtest, no draft and no stable version")
	assert_eq(UpdateCheck.newer_in(releases, "0.6.0.14"), [], "the newest has nothing to hear")
	assert_eq(UpdateCheck.newer_in('[{"tag_name": "beta-0.9.0"}]', "0.6.0.13"), [], "a stable release alone is none")
	assert_eq(UpdateCheck.newer_in('{"tag_name": "beta-0.9.0"}', "0.6.0.13"), [])
	assert_eq(UpdateCheck.newer_in("[]", "0.6.0.13"), [])


func _release(assets: Array, tag := "beta-0.5.21") -> Dictionary:
	return {"tag_name": tag, "html_url": "https://github.com/Sixius/H3Survivors/releases/tag/" + tag, "assets": assets}


func _asset(name := "H3Survivors-beta-0.5.21.exe", size: Variant = 123313920,
		digest: Variant = "sha256:434064136d5126a27836a364fe1c7f1763fb61f5e642282c547e3b9f40060082") -> Dictionary:
	return {"name": name, "size": size, "digest": digest,
			"browser_download_url": "https://github.com/Sixius/H3Survivors/releases/download/beta-0.5.21/" + name}


func test_the_releases_build_is_found_to_download() -> void:
	assert_eq(UpdateCheck.download_of(_release([{"name": "notes.txt"}, _asset()])), {
		"name": "H3Survivors-beta-0.5.21.exe",
		"url": "https://github.com/Sixius/H3Survivors/releases/download/beta-0.5.21/H3Survivors-beta-0.5.21.exe",
		"size": 123313920,
		"sha256": "434064136d5126a27836a364fe1c7f1763fb61f5e642282c547e3b9f40060082"})


func test_a_build_without_its_checks_is_not_downloaded() -> void:
	assert_eq(UpdateCheck.download_of(_release([])), {})
	assert_eq(UpdateCheck.download_of({"tag_name": "beta-0.5.21"}), {}, "no assets")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.5.20.exe")])), {}, "another version's build")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-playtest-0.5.21.exe")])), {}, "another kind of build")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.5.21.exe", 123, null)])), {}, "no digest")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.5.21.exe", 123, "md5:abc")])), {}, "not SHA-256")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.5.21.exe", 123, "sha256:xyz")])), {}, "a bad digest")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.5.21.exe", 0)])), {}, "no size")
	var elsewhere := _asset()
	elsewhere["browser_download_url"] = "https://example.com/H3Survivors-beta-0.5.21.exe"
	assert_eq(UpdateCheck.download_of(_release([elsewhere])), {}, "not from GitHub")


func test_the_playtest_downloads_only_its_own_build() -> void:
	GameFolder.playtest = true
	var tag := "playtest-0.6.0.17"
	var build := _asset("H3Survivors-playtest-0.6.0.17.exe")
	assert_eq(UpdateCheck.download_of(_release([_asset("H3Survivors-beta-0.6.0.17.exe"), build], tag))["name"],
			"H3Survivors-playtest-0.6.0.17.exe")


func test_the_newer_release_is_given_whole() -> void:
	var body := JSON.stringify(_release([_asset()]))
	assert_eq(UpdateCheck.newer_release(body, "0.5.20")["assets"].size(), 1)
	assert_eq(UpdateCheck.newer_release(body, "0.5.21"), {})
