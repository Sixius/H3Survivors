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
