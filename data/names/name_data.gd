class_name NameData
extends RefCounted
## The names riders are drawn from. Contributors: add to a list, keep names once per list, and
## read docs/NAMES.md first. A community is only a way to browse names: nothing in the game may
## depend on it, and it is never shown beside a character. Please correct us where we are wrong.

## First names common across Kenya.
const SHARED_MEN: Array[String] = ["Brian", "Kevin", "Dennis", "Victor", "Samuel", "Peter", "Joseph",
		"Collins", "Allan", "Felix"]
const SHARED_WOMEN: Array[String] = ["Faith", "Mercy", "Grace", "Joy", "Purity", "Sharon", "Esther",
		"Ruth", "Lilian", "Winnie"]

## In alphabetical order, as the menu shows them. "men" and "women" are the community's names, drawn
## as the last name after a shared first name. With "own_first" both names come from these lists, the
## last being a man's name, as a father's name is. "last_men" and "last_women" are family names.
const COMMUNITIES: Dictionary = {
	"Borana": {"own_first": true,
		"men": ["Guyo", "Galgalo", "Dida", "Wario", "Halake", "Boru", "Duba"],
		"women": ["Qabale", "Tume", "Darmi", "Talaso"]},
	"Embu": {
		"men": ["Njeru", "Nyaga", "Ireri", "Njue", "Mugo"],
		"women": ["Wanja", "Muthoni", "Wawira"]},
	"Kalenjin": {
		"men": ["Kiprop", "Kipkemboi", "Cheruiyot", "Kiprono", "Kibet", "Koech", "Rotich", "Kiplagat"],
		"women": ["Chebet", "Chepkoech", "Jepkosgei", "Jerono", "Cherono", "Chelimo", "Jepchirchir",
				"Chepngetich"]},
	"Kamba": {
		"men": ["Mutua", "Musyoka", "Kioko", "Mutiso", "Muema", "Kyalo", "Nzioka", "Makau"],
		"women": ["Mwende", "Mutheu", "Ndinda", "Nduku", "Kalondu", "Syombua", "Mumbua", "Wayua"]},
	"Kenyan Asian": {"own_first": true,
		"men": ["Arjun", "Rahul", "Kiran", "Amit", "Sanjay"],
		"women": ["Priya", "Anjali", "Meera", "Nisha", "Kavita"],
		"last_men": ["Patel", "Shah", "Singh"],
		"last_women": ["Patel", "Shah"]},
	"Kikuyu": {
		"men": ["Kamau", "Njoroge", "Mwangi", "Kariuki", "Maina", "Karanja", "Gitau", "Macharia",
				"Ng'ang'a"],
		"women": ["Wanjiku", "Wambui", "Njeri", "Nyambura", "Wairimu", "Wangui", "Wanjiru", "Waithera"]},
	"Kisii": {
		"men": ["Nyakundi", "Ondieki", "Onyancha", "Mogaka", "Makori", "Nyamweya", "Momanyi", "Omwenga"],
		"women": ["Kemunto", "Moraa", "Kwamboka", "Nyaboke", "Bosibori", "Kerubo", "Gesare", "Nyanchama"]},
	"Kuria": {
		"men": ["Chacha", "Mwita", "Marwa", "Wambura"],
		"women": ["Boke", "Gati", "Robi"]},
	"Luhya": {
		"men": ["Wafula", "Wekesa", "Barasa", "Simiyu", "Wanyama", "Shikuku", "Wanjala"],
		"women": ["Nekesa", "Nafula", "Nanjala", "Naliaka", "Nasimiyu", "Ayuma"]},
	"Luo": {
		"men": ["Otieno", "Ochieng'", "Omondi", "Odhiambo", "Onyango", "Okoth", "Ouma", "Owino"],
		"women": ["Achieng'", "Akinyi", "Atieno", "Adhiambo", "Awuor", "Anyango", "Akoth", "Apiyo"]},
	"Maasai": {
		"men": ["Lemayian", "Saitoti", "Leshan", "Koinet", "Sankale"],
		"women": ["Naserian", "Nashipae", "Resiato", "Silantoi", "Nasieku", "Naisiae", "Namunyak"]},
	"Meru": {
		"men": ["Murithi", "Mutwiri", "Kirimi", "Mwenda", "Gitonga", "Muriuki", "Koome", "Mutuma"],
		"women": ["Kendi", "Karimi", "Kagendo", "Nkatha", "Makena", "Gakii", "Kinya", "Mukami"]},
	"Mijikenda": {
		"men": ["Kazungu", "Katana", "Charo", "Karisa", "Baya", "Kahindi", "Chengo"],
		"women": ["Kadzo", "Mbodze", "Dama", "Kache", "Sidi", "Nyevu"]},
	"Somali": {"own_first": true,
		"men": ["Abdi", "Hassan", "Farah", "Warsame", "Noor", "Aden"],
		"women": ["Fatuma", "Halima", "Hodan", "Ifrah", "Sahra", "Nasra"]},
	"Swahili and coast": {"own_first": true,
		"men": ["Bakari", "Juma", "Salim", "Omar", "Khamis", "Athman"],
		"women": ["Mwanaisha", "Zuhura", "Mwanajuma", "Zainab", "Rukia", "Asha"]},
	"Taita": {
		"men": ["Mwakio", "Mwadime", "Mwangeka", "Mwachofi"],
		"women": ["Wakesho", "Mkamburi", "Mghoi", "Wakio"]},
	"Teso": {
		"men": ["Ekisa", "Emojong"],
		"women": ["Amoit", "Akiru"]},
	"Turkana": {
		"men": ["Ekai", "Lokwang", "Ekal", "Ekiru", "Ewoi"],
		"women": ["Akai", "Akiru", "Atabo"]},
}

## Biker nicknames in Swahili, for anyone.
const NICKNAMES: Array[String] = [
	"Radi", # thunderclap, lightning
	"Polepole", # slowly, gently
	"Kisiki", # tree stump: hard to shift
	"Upepo", # wind
	"Vumbi", # dust
	"Simba", # lion
	"Duma", # cheetah
	"Tufani", # storm
	"Moto", # fire
	"Mwamba", # rock
	"Nyota", # star
	"Mshale", # arrow
	"Chui", # leopard
	"Tai", # eagle
	"Swala", # gazelle
	"Twiga", # giraffe
	"Mvua", # rain
	"Jua", # sun
	"Kasi", # speed
	"Wimbi", # wave
	"Shujaa", # hero
	"Ndovu", # elephant
]

## Full names of well-known real people, which a random draw must not produce. A player may still
## type one. Add to it freely.
const BLOCKED: Array[String] = [
	# athletes
	"Victor Wanyama", "Dennis Onyango", "Ruth Chepngetich", "Mercy Cherono", "Grace Momanyi",
	"Joseph Mutua", "Winnie Chebet", "Allan Kiprono", "Esther Chebet", "Esther Wanjiru",
	"Samuel Wanjiru", "Faith Kipyegon", "Eliud Kipchoge",
	# politicians and public figures
	"Joseph Nyaga", "Amit Shah", "Sanjay Shah", "Raila Odinga", "William Ruto", "Uhuru Kenyatta",
	"Kalonzo Musyoka", "Martha Karua",
	# artists
	"Eric Wainaina", "Joseph Kamaru",
]


## The communities' titles, alphabetical.
static func communities() -> PackedStringArray:
	var list: Array = COMMUNITIES.keys()
	list.sort()
	return PackedStringArray(list)


static func is_blocked(first: String, last: String) -> bool:
	var full: String = (first + " " + last).to_lower()
	return BLOCKED.any(func(one: String) -> bool: return one.to_lower() == full)


## The first names a draw takes, for a community and a body ("man" or "woman").
static func drawn_firsts(community: String, body: String) -> Array:
	var group: Dictionary = COMMUNITIES[community]
	if group.get("own_first", false):
		return group["women" if body == "woman" else "men"]
	return SHARED_WOMEN if body == "woman" else SHARED_MEN


static func drawn_lasts(community: String, body: String) -> Array:
	var group: Dictionary = COMMUNITIES[community]
	if group.has("last_men"):
		return group["last_women" if body == "woman" else "last_men"]
	if group.get("own_first", false):
		return group["men"]
	return group["women" if body == "woman" else "men"]


## What a player can step through for a first or last name: the community's, or everyone's when
## community is empty. Alphabetical, each once.
static func choices(part: StringName, community: String, body: String) -> PackedStringArray:
	var found: Dictionary = {}
	for one: String in (communities() if community.is_empty() else PackedStringArray([community])):
		var list: Array = drawn_firsts(one, body) if part == &"first" else drawn_lasts(one, body)
		# A community's names serve as first names too.
		if part == &"first" and not COMMUNITIES[one].get("own_first", false):
			list = list + COMMUNITIES[one]["women" if body == "woman" else "men"]
		for name: String in list:
			found[name] = true
	var out: Array = found.keys()
	out.sort()
	return PackedStringArray(out)
