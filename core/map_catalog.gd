class_name MapCatalog
extends RefCounted
## Every map a ride can take place in: its id, the name shown and how to make it. A map is a node
## offering height_at, normal_at, surface_at, spawn_transform, zones and zone_center; one with
## trail() can be raced on. Map packs will add their entries here.

const TEST_PARK: StringName = &"test_park"
const MAI_MAHIU: StringName = &"mai_mahiu"
const HELLS_GATE: StringName = &"hells_gate"
const NAIROBI_PARK: StringName = &"nairobi_park"
const MAI_MAHIU_TOWN: StringName = &"mai_mahiu_town"
const LONGONOT: StringName = &"longonot"
const OLOLOKWE: StringName = &"ololokwe"
const NAIVASHA: StringName = &"naivasha"
const NAIVASHA_TOWN: StringName = &"naivasha_town"
const SALAMA_EMALI: StringName = &"salama_emali"
const KIBWEZI_TSAVO: StringName = &"kibwezi_tsavo"
const VOI_TARU: StringName = &"voi_taru"
const ATHI_RIVER: StringName = &"athi_river"
const SALGAA: StringName = &"salgaa"
const MERU_NITHI: StringName = &"meru_nithi"
const MOMBASA: StringName = &"mombasa"
const NGONG_HILLS: StringName = &"ngong_hills"
const MAGADI: StringName = &"magadi"
const KERICHO: StringName = &"kericho"
const ELDORET: StringName = &"eldoret"
const ITEN: StringName = &"iten"
const KABARNET: StringName = &"kabarnet"
const MENENGAI: StringName = &"menengai"
const SUSWA: StringName = &"suswa"
const OLORGESAILIE: StringName = &"olorgesailie"
const BOGORIA: StringName = &"bogoria"
const CHYULU: StringName = &"chyulu"
const MOUNT_KENYA: StringName = &"mount_kenya"
const ABERDARES: StringName = &"aberdares"
const SAMBURU: StringName = &"samburu"
const DIANI: StringName = &"diani"
const AMBOSELI: StringName = &"amboseli"
const TAITA: StringName = &"taita"
const RUMA: StringName = &"ruma"
const KISII: StringName = &"kisii"
const MIGORI: StringName = &"migori"
const KAKAMEGA: StringName = &"kakamega"
const KAKAMEGA_FOREST: StringName = &"kakamega_forest"
const BUNGOMA: StringName = &"bungoma"
const BUSIA: StringName = &"busia"
const KITALE: StringName = &"kitale"
const MALINDI: StringName = &"malindi"
const LAMU: StringName = &"lamu"
const LODWAR: StringName = &"lodwar"
const MARSABIT: StringName = &"marsabit"
const WATAMU: StringName = &"watamu"
const KIMANA: StringName = &"kimana"
const MARALAL: StringName = &"maralal"
const WOTE: StringName = &"wote"
const HOMA_BAY_TOWN: StringName = &"homa_bay_town"
const NANDI_HILLS: StringName = &"nandi_hills"
const BOMET: StringName = &"bomet"
const KAJIADO: StringName = &"kajiado"
const MACHAKOS: StringName = &"machakos"
const RUMURUTI: StringName = &"rumuruti"
const GARISSA: StringName = &"garissa"
const TAVETA: StringName = &"taveta"
const SIAYA: StringName = &"siaya"
const ISIOLO: StringName = &"isiolo"
const NANYUKI: StringName = &"nanyuki"
const NYAHURURU: StringName = &"nyahururu"
const ELIYE: StringName = &"eliye"
const LOITOKITOK: StringName = &"loitokitok"
const MOUNT_HOMA: StringName = &"mount_homa"
const SHIMBA: StringName = &"shimba"
const MARA: StringName = &"mara"
const KILIFI: StringName = &"kilifi"
const NAROK: StringName = &"narok"
const KWALE: StringName = &"kwale"
const KARURA: StringName = &"karura"
const KINUNGI: StringName = &"kinungi"
const LAKE_BARINGO: StringName = &"lake_baringo"
const NAKURU: StringName = &"nakuru"
const THIKA_ROAD: StringName = &"thika_road"
const THIKA_KARATINA: StringName = &"thika_karatina"
const NYERI_MURANGA: StringName = &"nyeri_muranga"
const KERUGOYA_EMBU: StringName = &"kerugoya_embu"
const NAIROBI: StringName = &"nairobi"
const KISUMU: StringName = &"kisumu"
const MOMBASA_CITY: StringName = &"mombasa_city"
const MBITA: StringName = &"mbita"
const HOMA_BAY: StringName = &"homa_bay"


class Info extends RefCounted:
	var id: StringName
	var title: String
	var half_extent: float ## m from the origin to the map's edge, in x and in z
	var half_size: Vector2 ## the same for each way, on a map that is longer than it is wide
	var has_trail: bool
	var make: Callable ## returns a new map node, not yet in the tree
	var listed: bool = true ## whether players are offered it; others are still being built
	var region: bool = false ## a RegionMap, which can be made ready ahead (see RegionWork)

	func _init(p_id: StringName, p_title: String, p_half_extent: float, p_has_trail: bool, p_make: Callable) -> void:
		id = p_id
		title = p_title
		half_extent = p_half_extent
		half_size = Vector2(p_half_extent, p_half_extent)
		has_trail = p_has_trail
		make = p_make


static var _maps: Array[Info] = []


## The maps to offer players, in the order a menu shows them.
static func all() -> Array[Info]:
	return every().filter(func(entry: Info) -> bool: return entry.listed)


## Every map there is, those not yet offered included.
static func every() -> Array[Info]:
	if _maps.is_empty():
		_maps.append(Info.new(MAI_MAHIU, "Mai Mahiu escarpment", 2048.0, true,
				func() -> Node3D: return MaiMahiu.new()))
		_add_place(HELLS_GATE, "Hell's Gate gorge", 2048.0, true)
		# Nobody races through a national park.
		_add_place(NAIROBI_PARK, "Nairobi National Park", 2048.0, true, false)
		# The road from Mai Mahiu to Naivasha: people live along it, so nobody races there either.
		_add_place(MAI_MAHIU_TOWN, "Mai Mahiu town", 2048.0, true, false)
		_add_place(LONGONOT, "Mount Longonot", 3072.0, true, false, 4096.0)
		_add_place(ELDORET, "Eldoret", 4096.0, true, false, 3072.0)
		_add_place(ITEN, "Iten and the Kerio Valley", 4096.0, true, false, 3072.0)
		_add_place(KABARNET, "Kabarnet and the Tugen Hills", 3072.0, true, false, 4096.0)
		_add_place(MENENGAI, "Menengai Crater", 4096.0, true, false, 3072.0)
		_add_place(SUSWA, "Mount Suswa", 4096.0, true, false)
		_add_place(OLORGESAILIE, "Mount Olorgesailie", 4096.0, true, false)
		_add_place(BOGORIA, "Lake Bogoria", 4096.0, true, false)
		_add_place(CHYULU, "Chyulu Hills", 4096.0, true, false)
		_add_place(MOUNT_KENYA, "Mount Kenya", 4096.0, true, false)
		_add_place(ABERDARES, "The Aberdares", 4096.0, true, false)
		_add_place(SAMBURU, "Samburu", 4096.0, true, false)
		_add_place(DIANI, "Diani Beach", 4096.0, true, false)
		_add_place(AMBOSELI, "Amboseli", 4096.0, true, false)
		_add_place(TAITA, "Taita Hills", 4096.0, true, false)
		_add_place(RUMA, "Ruma National Park", 4096.0, true, false)
		_add_place(KISII, "Kisii", 4096.0, true, false)
		_add_place(MIGORI, "Migori", 3072.0, true, false)
		_add_place(KAKAMEGA, "Kakamega", 3072.0, true, false)
		_add_place(KAKAMEGA_FOREST, "Kakamega Forest", 4096.0, true, false)
		_add_place(BUNGOMA, "Bungoma", 3072.0, true, false)
		_add_place(BUSIA, "Busia", 3072.0, true, false)
		_add_place(KITALE, "Kitale", 3072.0, true, false)
		_add_place(MALINDI, "Malindi", 3072.0, true, false)
		_add_place(LAMU, "Lamu", 3072.0, true, false)
		_add_place(LODWAR, "Lodwar", 3072.0, true, false)
		_add_place(MARSABIT, "Marsabit", 3072.0, true, false)
		_add_place(WATAMU, "Watamu", 4096.0, true, false)
		_add_place(KIMANA, "Kimana", 4096.0, true, false)
		_add_place(MARALAL, "Maralal", 3072.0, true, false)
		_add_place(WOTE, "Wote", 4096.0, true, false)
		_add_place(HOMA_BAY_TOWN, "Homa Bay town", 4096.0, true, false)
		_add_place(NANDI_HILLS, "Nandi Hills", 4096.0, true, false)
		_add_place(BOMET, "Bomet", 4096.0, true, false)
		_add_place(KAJIADO, "Kajiado", 4096.0, true, false)
		_add_place(MACHAKOS, "Machakos", 4096.0, true, false)
		_add_place(RUMURUTI, "Rumuruti", 4096.0, true, false)
		_add_place(GARISSA, "Garissa", 4096.0, true, false)
		_add_place(TAVETA, "Taveta", 4096.0, true, false)
		_add_place(SIAYA, "Siaya", 4096.0, true, false)
		_add_place(ISIOLO, "Isiolo", 4096.0, true, false)
		_add_place(NANYUKI, "Nanyuki", 4096.0, true, false)
		_add_place(NYAHURURU, "Nyahururu", 4096.0, true, false)
		_add_place(ELIYE, "Eliye Springs", 4096.0, true, false)
		_add_place(LOITOKITOK, "Loitokitok", 4096.0, true, false)
		_add_place(MOUNT_HOMA, "Mount Homa", 4096.0, true, false)
		_add_place(SHIMBA, "Shimba Hills", 4096.0, true, false)
		_add_place(MARA, "Maasai Mara", 4096.0, true, false)
		_add_place(KILIFI, "Kilifi Creek", 4096.0, true, false)
		_add_place(NAROK, "Narok", 4096.0, true, false)
		_add_place(KWALE, "Kwale", 3072.0, true, false, 4096.0)
		_add_place(LAKE_BARINGO, "Lake Baringo", 4096.0, true, false, 3072.0)
		_add_place(OLOLOKWE, "Mount Ololokwe", 4096.0, true, false, 3072.0)
		_add_place(NAIVASHA, "Lake Naivasha", 2048.0, true, false)
		_add_place(NAIVASHA_TOWN, "Naivasha town", 2048.0, true, false)
		# The road to Mombasa: towns at their real size, the road between them made short (see source/strip.js).
		_add_place(SALAMA_EMALI, "Salama to Emali", 6144.0, true, false, 2048.0)
		_add_place(KIBWEZI_TSAVO, "Kibwezi to Tsavo", 6144.0, true, false, 2048.0)
		_add_place(VOI_TARU, "Voi to Taru", 6144.0, true, false, 2048.0)
		_add_place(ATHI_RIVER, "Athi River", 2048.0, true, false)
		_add_place(SALGAA, "Salgaa", 2048.0, true, false)
		_add_place(MERU_NITHI, "Meru and Nithi Bridge", 4096.0, true, false, 2048.0)
		_add_place(MOMBASA, "Mariakani and Mombasa", 6144.0, true, false, 2048.0)
		_add_place(KINUNGI, "Kinungi and the Kinangop edge", 4096.0, true, false, 3072.0)
		_add_place(KARURA, "Karura Forest", 2048.0, true, false, 3072.0)
		_add_place(NGONG_HILLS, "Ngong Hills", 6144.0, true, false, 2048.0)
		_add_place(MAGADI, "Lake Magadi", 2048.0, true, false)
		_add_place(KERICHO, "Kericho", 3072.0, true, false, 2048.0)
		_add_place(NAKURU, "Elementaita and Nakuru", 6144.0, true, false, 2048.0)
		_add_place(THIKA_ROAD, "Thika superhighway", 6144.0, true, false, 2048.0)
		_add_place(THIKA_KARATINA, "Thika road to Karatina", 6144.0, true, false, 2048.0)
		_add_place(NYERI_MURANGA, "Nyeri and Murang'a", 6144.0, true, false, 2048.0)
		_add_place(KERUGOYA_EMBU, "Kerugoya and Embu", 6144.0, true, false, 2048.0)
		_maps.append(Info.new(TEST_PARK, "Test park", 256.0, false, func() -> Node3D: return TestPark.new()))
		_add_city(NAIROBI, "Nairobi city centre", true)
		_add_city(MOMBASA_CITY, "Mombasa city centre", true)
		_add_city(KISUMU, "Kisumu")
		_add_city(MBITA, "Mbita and Rusinga")
		_add_city(HOMA_BAY, "Homa Bay")
	return _maps


## A place from world/places, offered to players once it has been approved.
static func _add_place(id: StringName, title: String, half_extent: float, approved: bool = false,
		raced: bool = true, half_width: float = half_extent) -> void:
	var entry := Info.new(id, title, half_extent, raced, func() -> Node3D: return RegionMap.new(id))
	entry.half_size.x = half_width
	entry.listed = approved
	entry.region = true
	_maps.append(entry)


## A city from world/cities. Those by the lake are not offered on the start screen: one walks and sails there.
static func _add_city(id: StringName, title: String, approved: bool = false) -> void:
	var entry := Info.new(id, title, 1024.0, false, func() -> Node3D: return CityMap.new(id))
	entry.listed = approved
	_maps.append(entry)


## Null for an unknown id.
static func info(id: StringName) -> Info:
	for entry: Info in every():
		if entry.id == id:
			return entry
	return null
