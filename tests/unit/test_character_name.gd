extends TestCase
## Names: what typing and files may put in one, how they read, and what the random draw does.


func test_cleaning_keeps_real_names_and_drops_the_rest() -> void:
	for name: String in ["Ng'ang'a", "Ochieng'", "Ng\u2019ang\u2019a", "Mary-Anne", "Ole Lenku", "Zoë", "Нико", "محمد", "प्रिया"]:
		check(CharacterName.clean(name) == name, "kept: %s became %s" % [name, CharacterName.clean(name)])
	var cases: Array = [
		["  Faith \t\n  Chebet  ", "Faith Chebet"],
		["Ki\u0000pro\u0007p", "Kiprop"],
		["\u202eAmit\u200f\u200b\u2066", "Amit"],
		["[color=red]Amit[/color]", "Amit"],
		["[img]Amit", "Amit"],
		["%s%d100%", "sd"],
		["<b>{0}", "b"],
		["-Juma-", "Juma"],
		["\u3164\u3164", ""],
		["'' - ", ""],
		["1234 !?", ""],
		["", ""],
		["Zo\u0301\u0301\u0301\u0301\u0301e", "Zo\u0301\u0301e"],
	]
	for pair: Array in cases:
		check(CharacterName.clean(pair[0]) == pair[1], "%s gave '%s'" % [String(pair[0]).c_escape(), CharacterName.clean(pair[0])])
	check(CharacterName.clean("Abcdefghijklmnopqrstuvwxyz") == "Abcdefghijklmnopqrst", "twenty at most")
	check(CharacterName.clean("Abcdefghijklmnopqrs tuv") == "Abcdefghijklmnopqrs", "no space left at the end")
	for value: Variant in [null, 7, ["a"], {"a": 1}]:
		check(CharacterName.clean(value) == "", "not text: %s" % [value])


func test_full_and_short() -> void:
	var one: CharacterName = CharacterName.make("Faith", "Chebet", "Radi")
	check(one.full() == "Faith \"Radi\" Chebet" and one.short() == "Chebet", one.full())
	check(CharacterName.make("Faith", "").full() == "Faith" and CharacterName.make("Faith", "").short() == "Faith", "only a first")
	var nick: CharacterName = CharacterName.make("", "", "Radi")
	check(nick.full() == "Radi" and nick.short() == "Radi", "only a nickname: %s" % nick.full())
	check(CharacterName.from_dict(one.to_dict()).full() == one.full(), "to a dictionary and back")
	for junk: Variant in [null, 3, "x", [], {"first": 5, "last": ["a"], "nickname": null}]:
		check(CharacterName.from_dict(junk).is_empty(), "junk: %s" % [junk])
	check(CharacterName.from_dict({"first": "[b]" + "W".repeat(500)}).first.length() == 20, "a long one from a file")


func test_every_community_has_both_lists_and_no_name_twice() -> void:
	var titles: PackedStringArray = NameData.communities()
	check(titles.size() >= 18, "%d communities" % titles.size())
	var sorted_: Array = Array(titles)
	sorted_.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	check(Array(titles) == sorted_, "alphabetical: %s" % [titles])
	var lists: Array = [["shared men", NameData.SHARED_MEN], ["shared women", NameData.SHARED_WOMEN],
			["nicknames", NameData.NICKNAMES]]
	for title: String in titles:
		for part: String in ["men", "women"]:
			var list: Array = NameData.COMMUNITIES[title].get(part, [])
			check(list.size() >= 2, "%s has %s" % [title, part])
			lists.append([title + " " + part, list])
	var font: Font = ThemeDB.fallback_font
	for pair: Array in lists:
		var seen: Dictionary = {}
		for name: String in pair[1]:
			check(not seen.has(name.to_lower()), "%s twice in %s" % [name, pair[0]])
			seen[name.to_lower()] = true
			check(CharacterName.clean(name) == name, "%s is as typed" % name)
			for i: int in name.length():
				check(font.has_char(name.unicode_at(i)), "the font lacks a letter of %s" % name)
	for mark: String in ["\u2019", "\u2018", "\""]:
		check(font.has_char(mark.unicode_at(0)), "the font has %s" % mark)
	check(NameData.NICKNAMES.size() >= 20, "about twenty nicknames")
	for classic: RivalCharacter in RivalCharacter.roster():
		check(NameData.NICKNAMES.has(classic.shown_name), "%s is kept" % classic.shown_name)


func test_the_draw_spreads_over_all_communities_and_follows_the_body() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var made: Array[CharacterName] = []
	for i: int in 3400:
		made.append(CharacterName.random(rng, "woman" if i % 2 == 0 else "man"))
	for title: String in NameData.communities():
		for body: String in ["man", "woman"]:
			var firsts: Array = NameData.drawn_firsts(title, body)
			var lasts: Array = NameData.drawn_lasts(title, body)
			var count: int = 0
			for i: int in range(0 if body == "woman" else 1, made.size(), 2):
				if made[i].first in firsts and made[i].last in lasts:
					count += 1
			check(count >= 40, "%s %s: %d of 1700" % [title, body, count])
	for i: int in made.size():
		var women: bool = i % 2 == 0
		var other: Array = NameData.SHARED_MEN if women else NameData.SHARED_WOMEN
		check(not made[i].first in other and made[i].nickname.is_empty() and made[i].first != made[i].last,
				"%s drawn for a %s" % [made[i].full(), "woman" if women else "man"])


func test_blocked_full_names_are_never_drawn() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var reachable: int = 0
	for blocked: String in NameData.BLOCKED:
		var first: String = blocked.get_slice(" ", 0)
		var last: String = blocked.get_slice(" ", 1)
		for title: String in NameData.communities():
			for body: String in ["man", "woman"]:
				if not (first in NameData.drawn_firsts(title, body) and last in NameData.drawn_lasts(title, body)):
					continue
				reachable += 1
				var drawn: int = 0
				for i: int in 1500:
					var one: CharacterName = CharacterName.random(rng, body, title)
					drawn += 1 if one.first == first and one.last == last else 0
				check(drawn == 0, "%s drawn %d times" % [blocked, drawn])
	check(reachable >= 10, "%d of the list could have been drawn" % reachable)


func test_lists_to_step_through() -> void:
	var lasts: PackedStringArray = NameData.choices(&"last", "Kikuyu", "woman")
	check(lasts.has("Wanjiku") and not lasts.has("Kamau") and not lasts.has("Chebet"), "a woman's: %s" % [lasts])
	check(NameData.choices(&"first", "Kikuyu", "man").has("Brian"), "shared first names")
	check(NameData.choices(&"first", "Somali", "man").has("Abdi") and not NameData.choices(&"first", "Somali", "man").has("Brian"), "their own")
	var all: PackedStringArray = NameData.choices(&"last", "", "man")
	check(all.has("Kamau") and all.has("Otieno") and all.has("Patel"), "everyone's")
