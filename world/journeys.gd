class_name Journeys
extends RefCounted
## The roads that join the places of the world. Each way leaves one place at a road that really goes there
## and comes in at another; the country between is left out, with the hours it takes.
## Positions are on the map of the place, x and z in metres.

const WARN: float = 260.0 ## m before the end of the road at which the journey is announced
const REACH: float = 110.0 ## m to either side of the road's end that still count as leaving by it
const EDGE: float = 45.0 ## m inside the map's edge: well before the sessions turn anybody round
const PAST: float = 40.0 ## m beyond an end inside a map up to which one still leaves there
const INWARD: float = 150.0 ## m along the road from its end, where one arrives
const LANE: float = 1.9 ## m left of the middle: Kenya drives on the left
const FOOT: float = 230.0 ## m of height below which somebody at Mai Mahiu is at the foot of the escarpment
const START: StringName = &"mai_mahiu"

## by: the way by which one arrives. side: the part of the place it leaves from, where a place has parts.
const WAYS: Dictionary = {
	&"mai_mahiu_west": {"from": &"mai_mahiu", "end": Vector2(-2047.0, 490.0), "side": &"low", "to": &"mai_mahiu_town", "by": &"mai_mahiu_town_east",
		"road": "The road into Mai Mahiu town", "km": 1},
	# plain: the quick way, past everything there is to see.
	&"mai_mahiu_north": {"from": &"mai_mahiu", "end": Vector2(1658.0, -2048.0), "side": &"high", "plain": true, "to": &"kinungi", "by": &"kinungi_south",
		"road": "The highway to Kinungi and Naivasha", "km": 18},
	&"kinungi_south": {"from": &"kinungi", "end": Vector2(953.2, 4095.3), "plain": true, "to": &"mai_mahiu", "by": &"mai_mahiu_north",
		"road": "The highway to the top of the escarpment", "km": 18},
	&"kinungi_north": {"from": &"kinungi", "end": Vector2(-2440.2, -4094.4), "plain": true, "to": &"naivasha", "by": &"naivasha_north",
		"road": "The highway down to Naivasha", "km": 20},
	# The town lies against the western edge of the escarpment's map: the road goes straight on.
	&"mai_mahiu_town_east": {"from": &"mai_mahiu_town", "end": Vector2(2048.0, 489.5), "to": &"mai_mahiu", "by": &"mai_mahiu_west",
		"road": "The road to the escarpment", "km": 1},
	&"mai_mahiu_town_west": {"from": &"mai_mahiu_town", "end": Vector2(-2048.0, 1163.7), "to": &"kisumu", "by": &"kisumu_road",
		"road": "The road to Narok and Kisumu", "km": 290},
	&"mai_mahiu_town_north": {"from": &"mai_mahiu_town", "end": Vector2(-1053.5, -2048.0), "to": &"longonot", "by": &"longonot_east",
		"road": "The lower road to Longonot and Naivasha", "km": 10},
	&"longonot_east": {"from": &"longonot", "end": Vector2(4096.0, -1514.0), "to": &"mai_mahiu_town", "by": &"mai_mahiu_town_north",
		"road": "The lower road to Mai Mahiu", "km": 10},
	&"longonot_north": {"from": &"longonot", "end": Vector2(2426.3, -3072.0), "to": &"naivasha", "by": &"naivasha_south",
		"road": "The lower road to Naivasha", "km": 11},
	&"naivasha_south": {"from": &"naivasha", "end": Vector2(1679.5, 2048.0), "to": &"longonot", "by": &"longonot_north",
		"road": "The lower road to Longonot and Mai Mahiu", "km": 11},
	&"naivasha_north": {"from": &"naivasha", "end": Vector2(106.5, -2048.0), "plain": true, "to": &"kinungi", "by": &"kinungi_north",
		"road": "The highway to Kinungi and the escarpment", "km": 20},
	&"naivasha_lake": {"from": &"naivasha", "end": Vector2(-957.0, 2048.0), "to": &"hells_gate", "by": &"hells_gate_east",
		"road": "The lake road to Hell's Gate", "km": 20},
	&"mai_mahiu_east": {"from": &"mai_mahiu", "end": Vector2(2047.0, 40.0), "side": &"high", "to": &"nairobi_park", "by": &"nairobi_park_gate",
		"road": "The highway to Nairobi and its national park", "km": 65},
	# From the top of the escarpment to its foot and back: round by the highway, or down the trail and by the village road.
	# led: only for those whose journey goes that way; everybody else takes the other way that leaves there.
	&"mai_mahiu_down": {"from": &"mai_mahiu", "end": Vector2(2047.0, 40.0), "side": &"high", "led": true, "dirt": false, "to": &"mai_mahiu", "by": &"mai_mahiu_foot",
		"road": "The highway down the escarpment", "km": 22},
	&"mai_mahiu_foot": {"from": &"mai_mahiu", "end": Vector2(-1021.5, 2047.0), "side": &"low", "dirt": false, "to": &"mai_mahiu", "by": &"mai_mahiu_down",
		"road": "The highway up the escarpment", "km": 22},
	&"mai_mahiu_village": {"from": &"mai_mahiu", "end": Vector2(-736.4, 2047.0), "side": &"high", "dirt": true, "to": &"mai_mahiu", "by": &"mai_mahiu_climb",
		"road": "The village road down to the highway", "km": 3},
	&"mai_mahiu_climb": {"from": &"mai_mahiu", "end": Vector2(-1021.5, 2047.0), "side": &"low", "led": true, "dirt": true, "to": &"mai_mahiu", "by": &"mai_mahiu_village",
		"road": "The village road up to the trail", "km": 3},
	# One comes in short of the gate, so that it stands ahead.
	&"nairobi_park_gate": {"from": &"nairobi_park", "end": Vector2(2047.0, -596.0), "inward": 70.0, "to": &"mai_mahiu", "by": &"mai_mahiu_east",
		"road": "The highway to Limuru and Mai Mahiu", "km": 65},
	&"hells_gate_east": {"from": &"hells_gate", "end": Vector2(2047.0, -809.0), "inward": 80.0, "to": &"naivasha", "by": &"naivasha_lake",
		"road": "The lake road to Naivasha", "km": 20},
	&"salama_south": {"from": &"salama_emali", "end": Vector2(13.3, 6143.0), "to": &"kibwezi_tsavo", "by": &"kibwezi_north",
		"road": "The highway to Mombasa", "km": 62},
	&"kibwezi_north": {"from": &"kibwezi_tsavo", "end": Vector2(-93.6, -6143.0), "to": &"salama_emali", "by": &"salama_south",
		"road": "The highway to Nairobi", "km": 62},
	&"tsavo_south": {"from": &"kibwezi_tsavo", "end": Vector2(-2.6, 6142.0), "to": &"voi_taru", "by": &"voi_north",
		"road": "The highway to Mombasa", "km": 49},
	&"voi_north": {"from": &"voi_taru", "end": Vector2(24.2, -6143.7), "to": &"kibwezi_tsavo", "by": &"tsavo_south",
		"road": "The highway to Nairobi", "km": 49},
	&"nairobi_park_mombasa": {"from": &"nairobi_park", "end": Vector2(2047.0, -596.0), "inward": 70.0, "led": true, "to": &"athi_river", "by": &"athi_north",
		"road": "The highway to Mombasa", "km": 25},
	&"athi_north": {"from": &"athi_river", "end": Vector2(0.0, -2046.8), "to": &"nairobi_park", "by": &"nairobi_park_mombasa",
		"road": "The highway to Nairobi", "km": 25},
	&"athi_south": {"from": &"athi_river", "end": Vector2(0.3, 2047.7), "to": &"salama_emali", "by": &"salama_north",
		"road": "The highway to Mombasa", "km": 52},
	&"salama_north": {"from": &"salama_emali", "end": Vector2(1.1, -6143.0), "to": &"athi_river", "by": &"athi_south",
		"road": "The highway to Nairobi", "km": 52},
	&"naivasha_town_road": {"from": &"naivasha", "end": Vector2(106.5, -2048.0), "led": true, "to": &"naivasha_town", "by": &"naivasha_town_south",
		"road": "The road into Naivasha town", "km": 1},
	&"naivasha_town_south": {"from": &"naivasha_town", "end": Vector2(530.0, 2047.0), "to": &"naivasha", "by": &"naivasha_town_road",
		"road": "The road to the lake", "km": 1},
	&"naivasha_town_north": {"from": &"naivasha_town", "end": Vector2(-928.0, -2047.0), "to": &"nakuru", "by": &"nakuru_north",
		"road": "The highway to Lake Elementaita and Nakuru", "km": 52},
	&"nakuru_north": {"from": &"nakuru", "end": Vector2(-798.4, -6142.0), "to": &"naivasha_town", "by": &"naivasha_town_north",
		"road": "The highway to Naivasha", "km": 52},
	&"nakuru_south": {"from": &"nakuru", "end": Vector2(-967.6, 6142.7), "to": &"salgaa", "by": &"salgaa_north",
		"road": "The highway to Salgaa and Kericho", "km": 40},
	&"salgaa_north": {"from": &"salgaa", "end": Vector2(0.0, -2046.3), "to": &"nakuru", "by": &"nakuru_south",
		"road": "The highway to Nakuru and Naivasha", "km": 40},
	&"nairobi_park_city": {"from": &"nairobi_park", "end": Vector2(2047.0, -596.0), "inward": 70.0, "led": true, "to": &"nairobi", "by": &"nairobi_south",
		"road": "Uhuru Highway to the middle of Nairobi", "km": 10},
	# Dual carriageways all three: out on one side, in on the other.
	&"nairobi_south": {"from": &"nairobi", "end": Vector2(-53.3, 1024.0), "in": [Vector2(-122.6, 928.6), Vector2(-129.0, 918.4)], "to": &"nairobi_park", "by": &"nairobi_park_city",
		"road": "Mombasa Road to the national park and Mombasa", "km": 10},
	&"nairobi_north": {"from": &"nairobi", "end": Vector2(66.7, -1024.0), "in": [Vector2(-34.1, -928.7), Vector2(-44.4, -922.3)], "to": &"thika_road", "by": &"superhighway_south",
		"road": "The superhighway to Thika, Karatina and Meru", "km": 15},
	&"nairobi_karura": {"from": &"nairobi", "end": Vector2(66.7, -1024.0), "in": [Vector2(-34.1, -928.7), Vector2(-44.4, -922.3)], "led": true, "to": &"karura", "by": &"karura_south",
		"road": "Kiambu Road to Karura Forest", "km": 7},
	&"karura_south": {"from": &"karura", "end": Vector2(1344.2, 2045.9), "to": &"nairobi", "by": &"nairobi_karura",
		"road": "Kiambu Road to the city centre", "km": 7},
	&"nairobi_west": {"from": &"nairobi", "end": Vector2(-993.6, -1024.0), "in": [Vector2(-928.8, -911.3), Vector2(-925.1, -899.8)], "to": &"mai_mahiu", "by": &"mai_mahiu_city",
		"road": "Waiyaki Way to Limuru and Mai Mahiu", "km": 58},
	&"mai_mahiu_city": {"from": &"mai_mahiu", "end": Vector2(2047.0, 40.0), "side": &"high", "led": true, "to": &"nairobi", "by": &"nairobi_west",
		"road": "The highway to the middle of Nairobi", "km": 58},
	&"superhighway_south": {"from": &"thika_road", "end": Vector2(-3.2, 6143.0), "to": &"nairobi", "by": &"nairobi_north",
		"road": "The superhighway to the middle of Nairobi", "km": 15},
	&"superhighway_north": {"from": &"thika_road", "end": Vector2(155.0, -6142.7), "to": &"thika_karatina", "by": &"thika_south",
		"road": "The superhighway to Thika, Karatina and Meru", "km": 18, "beyond": 60},
	&"thika_south": {"from": &"thika_karatina", "end": Vector2(0.0, -6142.0), "to": &"thika_road", "by": &"superhighway_north",
		"road": "The superhighway to Nairobi", "km": 18, "beyond": 60},
	# At Kenol the road to Murang'a leaves the highway, and at Kiganjo the road to Nyeri does.
	&"kenol_muranga": {"from": &"thika_road", "end": Vector2(155.0, -6142.7), "led": true, "to": &"nyeri_muranga", "by": &"muranga_south",
		"road": "The road by Kenol to Murang'a and Nyeri", "km": 55},
	&"muranga_south": {"from": &"nyeri_muranga", "end": Vector2(-170.6, 6142.0), "to": &"thika_road", "by": &"kenol_muranga",
		"road": "The road by Kenol to the superhighway and Nairobi", "km": 55},
	&"kiganjo_nyeri": {"from": &"thika_karatina", "end": Vector2(17.7, 6142.0), "led": true, "to": &"nyeri_muranga", "by": &"nyeri_north",
		"road": "The road by Kiganjo to Nyeri", "km": 32},
	&"kinangop_aberdares": {"from": &"naivasha_town", "end": Vector2(-928.0, -2047.0), "led": true, "to": &"aberdares", "by": &"aberdares_west",
		"road": "The road over the Kinangop and the track up into the Aberdares", "km": 54},
	&"aberdares_west": {"from": &"aberdares", "end": Vector2(-4093.7, -1701.2), "to": &"naivasha_town", "by": &"kinangop_aberdares",
		"road": "The track down to the Kinangop and the road to Naivasha", "km": 54},
	&"nyeri_aberdares": {"from": &"nyeri_muranga", "end": Vector2(247.9, -6143.0), "led": true, "to": &"aberdares", "by": &"aberdares_east",
		"road": "The track from Nyeri up into the Aberdares", "km": 38},
	&"aberdares_east": {"from": &"aberdares", "end": Vector2(4095.9, -1757.1), "to": &"nyeri_muranga", "by": &"nyeri_aberdares",
		"road": "The track down to Nyeri", "km": 38},
	&"nyeri_mount_kenya": {"from": &"nyeri_muranga", "end": Vector2(247.9, -6143.0), "led": true, "to": &"mount_kenya", "by": &"mount_kenya_west",
		"road": "The road to Naro Moru and the track up Mount Kenya", "km": 72},
	&"mount_kenya_west": {"from": &"mount_kenya", "end": Vector2(-4095.7, 1973.1), "to": &"nyeri_muranga", "by": &"nyeri_mount_kenya",
		"road": "The track down to Naro Moru and the road to Nyeri", "km": 72},
	&"meru_mount_kenya": {"from": &"meru_nithi", "end": Vector2(-12.2, -4094.8), "led": true, "to": &"mount_kenya", "by": &"mount_kenya_north",
		"road": "The road by Timau and the Sirimon track up Mount Kenya", "km": 88},
	&"mount_kenya_north": {"from": &"mount_kenya", "end": Vector2(-1920.7, -4094.1), "to": &"meru_nithi", "by": &"meru_mount_kenya",
		"road": "The Sirimon track down to Timau and the road to Meru", "km": 88},
	&"nyeri_north": {"from": &"nyeri_muranga", "end": Vector2(247.9, -6143.0), "to": &"thika_karatina", "by": &"kiganjo_nyeri",
		"road": "The road by Kiganjo to Karatina and Meru", "km": 32},
	&"karatina_north": {"from": &"thika_karatina", "end": Vector2(17.7, 6142.0), "to": &"kerugoya_embu", "by": &"kerugoya_north",
		"road": "The road to Kerugoya, Embu and Meru", "km": 28},
	&"kerugoya_north": {"from": &"kerugoya_embu", "end": Vector2(-1313.3, -6142.0), "to": &"thika_karatina", "by": &"karatina_north",
		"road": "The road to Karatina, Nyeri and Nairobi", "km": 28},
	&"embu_south": {"from": &"kerugoya_embu", "end": Vector2(-9.4, 6142.0), "to": &"meru_nithi", "by": &"nithi_south",
		"road": "The highway to Nithi Bridge and Meru", "km": 62},
	&"nithi_south": {"from": &"meru_nithi", "end": Vector2(-703.0, 4095.5), "to": &"kerugoya_embu", "by": &"embu_south",
		"road": "The highway to Embu, Karatina and Nairobi", "km": 62},
	&"meru_north": {"from": &"meru_nithi", "end": Vector2(-12.2, -4094.8), "led": true, "to": &"ololokwe", "by": &"ololokwe_south",
		"road": "The highway to Isiolo and Mount Ololokwe", "km": 130},
	&"meru_samburu": {"from": &"meru_nithi", "end": Vector2(-12.2, -4094.8), "led": true, "to": &"samburu", "by": &"samburu_south",
		"road": "The road by Isiolo down to Samburu", "km": 92},
	&"samburu_south": {"from": &"samburu", "end": Vector2(894.6, 4095.7), "led": true, "to": &"meru_nithi", "by": &"meru_samburu",
		"road": "The road by Isiolo up to Meru", "km": 92},
	&"ololokwe_samburu": {"from": &"ololokwe", "end": Vector2(409.5, 4094.6), "led": true, "to": &"samburu", "by": &"samburu_east",
		"road": "The road to Archers Post and the track to Samburu", "km": 36},
	&"samburu_east": {"from": &"samburu", "end": Vector2(4093.8, 2723.8), "to": &"ololokwe", "by": &"ololokwe_samburu",
		"road": "The track to Archers Post and the road to Ololokwe", "km": 36},
	&"ololokwe_south": {"from": &"ololokwe", "end": Vector2(409.5, 4094.6), "led": true, "to": &"meru_nithi", "by": &"meru_north",
		"road": "The highway to Isiolo and Meru", "km": 130},
	&"taru_south": {"from": &"voi_taru", "end": Vector2(0.3, 6142.6), "to": &"mombasa", "by": &"mariakani_north",
		"road": "The highway to Mombasa", "km": 45},
	&"mariakani_north": {"from": &"mombasa", "end": Vector2(1.5, -6142.0), "to": &"voi_taru", "by": &"taru_south",
		"road": "The highway to Nairobi", "km": 45},
	# inside: the way leaves in the middle of its map, where the island begins; the city itself has a map of its own.
	&"mombasa_island": {"from": &"mombasa", "end": Vector2(860.6, 2721.0), "inside": true, "in": [Vector2(815.0, 2578.1), Vector2(808.9, 2559.0)], "to": &"mombasa_city", "by": &"mombasa_city_north",
		"road": "Jomo Kenyatta Avenue to the middle of Mombasa", "km": 1},
	&"mombasa_city_north": {"from": &"mombasa_city", "end": Vector2(-641.0, -1024.0), "in": [Vector2(-577.3, -944.2), Vector2(-535.3, -884.0)], "to": &"mombasa", "by": &"mombasa_island",
		"road": "Jomo Kenyatta Avenue to the highway and Nairobi", "km": 1},
	&"mombasa_city_south": {"from": &"mombasa_city", "end": Vector2(-312.0, 1024.0), "in": [Vector2(-286.5, 957.2), Vector2(-277.2, 942.5)], "to": &"diani", "by": &"diani_north",
		"road": "The Likoni ferry and the south coast road to Diani Beach", "km": 32},
	&"diani_north": {"from": &"diani", "end": Vector2(-1871.9, -4093.6), "to": &"mombasa_city", "by": &"mombasa_city_south",
		"road": "The south coast road and the Likoni ferry to Mombasa", "km": 32},
	# Over the bridge at Nyali and up the coast. The road has two carriageways where it leaves.
	&"mombasa_kilifi": {"from": &"mombasa", "end": Vector2(2047.0, 2011.6), "in": [Vector2(1976.2, 2012.8), Vector2(1904.7, 2004.4)], "to": &"kilifi", "by": &"kilifi_south",
		"road": "The north coast road to Kilifi Creek", "km": 56},
	&"kilifi_south": {"from": &"kilifi", "end": Vector2(-1997.5, 4094.3), "to": &"mombasa", "by": &"mombasa_kilifi",
		"road": "The north coast road to Mombasa", "km": 56},
	&"nairobi_park_ngong": {"from": &"nairobi_park", "end": Vector2(2047.0, -596.0), "inward": 70.0, "led": true, "to": &"ngong_hills", "by": &"ngong_east",
		"road": "The road to the Ngong Hills and Magadi", "km": 30},
	&"ngong_east": {"from": &"ngong_hills", "end": Vector2(2045.4, 3782.9), "to": &"nairobi_park", "by": &"nairobi_park_ngong",
		"road": "The road to Nairobi", "km": 30},
	&"ngong_west": {"from": &"ngong_hills", "end": Vector2(-2047.4, 4936.3), "to": &"olorgesailie", "by": &"olorgesailie_east",
		"road": "The Magadi road to Mount Olorgesailie", "km": 50},
	&"olorgesailie_east": {"from": &"olorgesailie", "end": Vector2(4093.2, 2173.3), "to": &"ngong_hills", "by": &"ngong_west",
		"road": "The road up to the Ngong Hills", "km": 50},
	&"olorgesailie_west": {"from": &"olorgesailie", "end": Vector2(-4093.2, -1490.3), "to": &"magadi", "by": &"magadi_north",
		"road": "The road down to Lake Magadi", "km": 35},
	&"magadi_north": {"from": &"magadi", "end": Vector2(1602.9, -2046.5), "to": &"olorgesailie", "by": &"olorgesailie_west",
		"road": "The road by Mount Olorgesailie to the Ngong Hills", "km": 35},
	&"salgaa_south": {"from": &"salgaa", "end": Vector2(-1.2, 2047.2), "to": &"kericho", "by": &"kericho_north",
		"road": "The highway to Kericho and Kisumu", "km": 78},
	# At Mau Summit, some way south of the map, the road to Eldoret leaves that to Kericho.
	&"salgaa_eldoret": {"from": &"salgaa", "end": Vector2(-1.2, 2047.2), "led": true, "to": &"eldoret", "by": &"eldoret_south",
		"road": "The highway by Timboroa to Eldoret", "km": 118},
	&"eldoret_south": {"from": &"eldoret", "end": Vector2(2085.0, 4094.1), "to": &"salgaa", "by": &"salgaa_eldoret",
		"road": "The highway by Timboroa to Salgaa and Nakuru", "km": 118},
	&"eldoret_iten": {"from": &"eldoret", "end": Vector2(2926.9, -4095.6), "to": &"iten", "by": &"iten_west",
		"road": "The road to Iten and the Kerio Valley", "km": 28},
	&"iten_west": {"from": &"iten", "end": Vector2(-3069.4, -1708.9), "to": &"eldoret", "by": &"eldoret_iten",
		"road": "The road to Eldoret, Salgaa and Nakuru", "km": 28},
	# Two roads meet at Marigat, south of the lake: that from Nakuru and that over the hills of Kabarnet.
	&"mai_mahiu_town_suswa": {"from": &"mai_mahiu_town", "end": Vector2(-2048.0, 1163.7), "led": true, "to": &"suswa", "by": &"suswa_east",
		"road": "The Narok road and the track to Mount Suswa", "km": 38},
	&"suswa_east": {"from": &"suswa", "end": Vector2(4094.2, -3585.8), "to": &"mai_mahiu_town", "by": &"mai_mahiu_town_suswa",
		"road": "The track down to Mai Mahiu", "km": 38},
	&"nakuru_menengai": {"from": &"nakuru", "end": Vector2(-967.6, 6142.7), "led": true, "to": &"menengai", "by": &"menengai_west",
		"road": "The road up to the rim of Menengai Crater", "km": 9},
	&"menengai_west": {"from": &"menengai", "end": Vector2(-3069.9, 1180.1), "to": &"nakuru", "by": &"nakuru_menengai",
		"road": "The road down to Nakuru", "km": 9},
	&"nakuru_baringo": {"from": &"nakuru", "end": Vector2(-967.6, 6142.7), "led": true, "to": &"lake_baringo", "by": &"baringo_south",
		"road": "The road by Mogotio and Marigat to Lake Baringo", "km": 115},
	&"baringo_south": {"from": &"lake_baringo", "end": Vector2(-1236.6, 4095.1), "to": &"nakuru", "by": &"nakuru_baringo",
		"road": "The road by Marigat and Mogotio to Nakuru", "km": 115},
	&"kibwezi_chyulu": {"from": &"kibwezi_tsavo", "end": Vector2(-93.6, -6143.0), "led": true, "to": &"chyulu", "by": &"chyulu_east",
		"road": "The track from Kibwezi up into the Chyulu Hills", "km": 40},
	&"chyulu_east": {"from": &"chyulu", "end": Vector2(4095.4, -2935.2), "to": &"kibwezi_tsavo", "by": &"kibwezi_chyulu",
		"road": "The track down to Kibwezi", "km": 40},
	&"tsavo_chyulu": {"from": &"kibwezi_tsavo", "end": Vector2(-2.6, 6142.0), "led": true, "to": &"chyulu", "by": &"chyulu_south",
		"road": "The track by the lava fields of Tsavo to the Chyulu Hills", "km": 65},
	&"chyulu_south": {"from": &"chyulu", "end": Vector2(2876.7, 4095.7), "to": &"kibwezi_tsavo", "by": &"tsavo_chyulu",
		"road": "The track by the lava fields to Tsavo", "km": 65},
	&"chyulu_amboseli": {"from": &"chyulu", "end": Vector2(-1996.0, 4093.6), "to": &"amboseli", "by": &"amboseli_chyulu",
		"road": "The track over the plains to Amboseli", "km": 78},
	&"amboseli_chyulu": {"from": &"amboseli", "end": Vector2(4094.9, -2335.8), "led": true, "to": &"chyulu", "by": &"chyulu_amboseli",
		"road": "The track over the plains to the Chyulu Hills", "km": 78},
	&"voi_taita": {"from": &"voi_taru", "end": Vector2(-2046.5, -5534.0), "to": &"taita", "by": &"taita_south",
		"road": "The road by Mwatate up into the Taita Hills", "km": 42},
	&"taita_south": {"from": &"taita", "end": Vector2(3141.5, 4093.2), "to": &"voi_taru", "by": &"voi_taita",
		"road": "The road by Mwatate down to Voi", "km": 42},
	&"mai_mahiu_town_narok": {"from": &"mai_mahiu_town", "end": Vector2(-2048.0, 1163.7), "led": true, "to": &"narok", "by": &"narok_east",
		"road": "The road by Suswa to Narok", "km": 92},
	&"narok_east": {"from": &"narok", "end": Vector2(4093.3, 794.2), "to": &"mai_mahiu_town", "by": &"mai_mahiu_town_narok",
		"road": "The road by Suswa to Mai Mahiu", "km": 92},
	&"narok_mara": {"from": &"narok", "end": Vector2(-4093.7, 1717.2), "in": [Vector2(-4020.6, 1736.2), Vector2(-3951.4, 1755.5)], "to": &"mara", "by": &"mara_north",
		"road": "The road by Ewaso Ng'iro to the Maasai Mara", "km": 98},
	&"mara_north": {"from": &"mara", "end": Vector2(1106.2, -4094.5), "to": &"narok", "by": &"narok_mara",
		"road": "The road by Ewaso Ng'iro to Narok", "km": 98},
	&"diani_kwale": {"from": &"diani", "end": Vector2(-4094.0, -1852.1), "to": &"kwale", "by": &"kwale_east",
		"road": "The road up to Kwale", "km": 17},
	&"shimba_east": {"from": &"shimba", "end": Vector2(4094.0, -1700.3), "to": &"kwale", "by": &"kwale_south",
		"road": "The road to Kwale", "km": 9},
	&"kwale_east": {"from": &"kwale", "end": Vector2(4093.3, 2253.5), "to": &"diani", "by": &"diani_kwale",
		"road": "The road down to Diani Beach", "km": 17},
	&"kwale_south": {"from": &"kwale", "end": Vector2(-2276.3, 3069.2), "to": &"shimba", "by": &"shimba_east",
		"road": "The road into the Shimba Hills", "km": 9},
	&"baringo_bogoria": {"from": &"lake_baringo", "end": Vector2(-1236.6, 4095.1), "led": true, "to": &"bogoria", "by": &"bogoria_north",
		"road": "The road by Marigat and Loboi to Lake Bogoria", "km": 58},
	&"bogoria_north": {"from": &"bogoria", "end": Vector2(-1479.5, -4095.7), "to": &"lake_baringo", "by": &"baringo_bogoria",
		"road": "The road by Loboi and Marigat to Lake Baringo", "km": 58},
	&"nakuru_bogoria": {"from": &"nakuru", "end": Vector2(-967.6, 6142.7), "led": true, "to": &"bogoria", "by": &"bogoria_south",
		"road": "The road by Mogotio to Lake Bogoria", "km": 80},
	&"bogoria_south": {"from": &"bogoria", "end": Vector2(1305.4, 4095.6), "to": &"nakuru", "by": &"nakuru_bogoria",
		"road": "The track by Emsos and Mogotio to Nakuru", "km": 80},
	&"iten_kabarnet": {"from": &"iten", "end": Vector2(-253.1, 4093.2), "to": &"kabarnet", "by": &"kabarnet_west",
		"road": "The road across the Kerio Valley to Kabarnet", "km": 57},
	&"kabarnet_west": {"from": &"kabarnet", "end": Vector2(-4095.7, -276.9), "to": &"iten", "by": &"iten_kabarnet",
		"road": "The road down to the Kerio Valley and Iten", "km": 57},
	&"kabarnet_east": {"from": &"kabarnet", "end": Vector2(4093.9, 113.5), "to": &"lake_baringo", "by": &"baringo_kabarnet",
		"road": "The road by Marigat to Lake Baringo", "km": 58},
	&"baringo_kabarnet": {"from": &"lake_baringo", "end": Vector2(-1236.6, 4095.1), "led": true, "to": &"kabarnet", "by": &"kabarnet_east",
		"road": "The road up the Tugen Hills to Kabarnet", "km": 58},
	&"kericho_north": {"from": &"kericho", "end": Vector2(-1109.2, -3071.8), "to": &"salgaa", "by": &"salgaa_south",
		"road": "The highway to Salgaa and Nakuru", "km": 78},
	&"kericho_south": {"from": &"kericho", "end": Vector2(-1033.5, 3070.8), "to": &"kisumu", "by": &"kisumu_kericho",
		"road": "The highway to Kisumu", "km": 82},
	&"kisumu_kericho": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"kericho", "by": &"kericho_south",
		"road": "The road to Kericho and Salgaa", "km": 82},
	# A dual carriageway: one comes in on the other side of it, from the first point of "in" towards the second.
	&"kisumu_road": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "to": &"mai_mahiu_town", "by": &"mai_mahiu_town_west",
		"road": "The road to Narok and Mai Mahiu", "km": 290},
	&"kisumu_ruma": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"ruma", "by": &"ruma_east",
		"road": "The road by Ahero, Oyugis and Homa Bay to Ruma", "km": 142},
	&"ruma_east": {"from": &"ruma", "end": Vector2(4094.1, 2668.1), "to": &"kisumu", "by": &"kisumu_ruma",
		"road": "The road by Homa Bay and Oyugis to Kisumu", "km": 142},
	&"kisumu_kisii": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"kisii", "by": &"kisii_north",
		"road": "The road by Ahero and Oyugis to Kisii", "km": 112},
	&"kisii_north": {"from": &"kisii", "end": Vector2(-1663.5, -4095.4), "to": &"kisumu", "by": &"kisumu_kisii",
		"road": "The road by Oyugis and Ahero to Kisumu", "km": 112},
	&"kisii_west": {"from": &"kisii", "end": Vector2(-4094.3, -895.4), "in": [Vector2(-4075.3, -904.9), Vector2(-4004.0, -914.8)], "to": &"ruma", "by": &"ruma_kisii",
		"road": "The road by Rongo and Homa Bay to Ruma", "km": 92},
	&"ruma_kisii": {"from": &"ruma", "end": Vector2(4094.1, 2668.1), "led": true, "to": &"kisii", "by": &"kisii_west",
		"road": "The road by Homa Bay and Rongo to Kisii", "km": 92},
	&"migori_north": {"from": &"migori", "end": Vector2(238.6, -3070.7), "to": &"kisii", "by": &"kisii_migori",
		"road": "The highway by Awendo and Rongo to Kisii", "km": 72},
	&"kisii_migori": {"from": &"kisii", "end": Vector2(-4094.3, -895.4), "in": [Vector2(-4075.3, -904.9), Vector2(-4004.0, -914.8)], "led": true, "to": &"migori", "by": &"migori_north",
		"road": "The highway by Rongo and Awendo to Migori", "km": 72},
	&"kakamega_south": {"from": &"kakamega", "end": Vector2(-682.3, 3070.2), "to": &"kisumu", "by": &"kisumu_kakamega",
		"road": "The highway by Chavakali and Majengo down to Kisumu", "km": 52},
	&"kisumu_kakamega": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"kakamega", "by": &"kakamega_south",
		"road": "The highway up by Majengo and Chavakali to Kakamega", "km": 52},
	&"forest_west": {"from": &"kakamega_forest", "end": Vector2(-4093.6, -576.6), "to": &"kakamega", "by": &"kakamega_east",
		"road": "The forest road out to Kakamega", "km": 9},
	&"kakamega_east": {"from": &"kakamega", "end": Vector2(3070.2, 1657.8), "to": &"kakamega_forest", "by": &"forest_west",
		"road": "The road east into Kakamega Forest", "km": 9},
	&"bungoma_south": {"from": &"bungoma", "end": Vector2(-720.0, 3072.0), "to": &"kakamega", "by": &"kakamega_west",
		"road": "The road by Mumias to Kakamega", "km": 62},
	&"kakamega_west": {"from": &"kakamega", "end": Vector2(-3070.9, 790.7), "to": &"bungoma", "by": &"bungoma_south",
		"road": "The road by Mumias to Bungoma", "km": 62},
	&"busia_north": {"from": &"busia", "end": Vector2(1921.1, -3069.9), "to": &"bungoma", "by": &"bungoma_north",
		"road": "The highway by Malaba to Bungoma", "km": 61},
	&"bungoma_north": {"from": &"bungoma", "end": Vector2(-774.9, -3069.2), "to": &"busia", "by": &"busia_north",
		"road": "The highway by Malaba to Busia", "km": 61},
	&"busia_east": {"from": &"busia", "end": Vector2(3070.8, 1841.5), "to": &"kisumu", "by": &"kisumu_busia",
		"road": "The highway by Ugunja and Maseno to Kisumu", "km": 113},
	&"kisumu_busia": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"busia", "by": &"busia_east",
		"road": "The highway by Maseno and Ugunja to Busia", "km": 113},
	&"kitale_south": {"from": &"kitale", "end": Vector2(-1607.0, 3071.3), "to": &"kakamega", "by": &"kakamega_north",
		"road": "The highway by Kiminini and Webuye to Kakamega", "km": 110},
	&"kakamega_north": {"from": &"kakamega", "end": Vector2(-1765.8, -3070.7), "to": &"kitale", "by": &"kitale_south",
		"road": "The highway by Webuye and Kiminini to Kitale", "km": 110},
	&"kitale_eldoret": {"from": &"kitale", "end": Vector2(282.3, 3069.9), "to": &"eldoret", "by": &"eldoret_west",
		"road": "The highway by Moi's Bridge to Eldoret", "km": 70},
	&"eldoret_west": {"from": &"eldoret", "end": Vector2(-3070.4, -955.1), "to": &"kitale", "by": &"kitale_eldoret",
		"road": "The highway by Moi's Bridge to Kitale", "km": 70},
	&"lamu_jetty": {"from": &"lamu", "end": Vector2(563.9, 164.7), "in": [Vector2(513.0, 88.0), Vector2(470.0, 28.0)], "inside": true, "to": &"malindi", "by": &"malindi_north",
		"road": "The boat to Mokowe and the road by Witu and Garsen to Malindi", "km": 224},
	&"malindi_north": {"from": &"malindi", "end": Vector2(503.9, -3070.0), "to": &"lamu", "by": &"lamu_jetty",
		"road": "The road by Garsen and Witu, and the boat to Lamu", "km": 224},
	&"lodwar_south": {"from": &"lodwar", "end": Vector2(1514.6, 3071.0), "to": &"kitale", "by": &"kitale_north",
		"road": "The highway by Lokichar and Kapenguria to Kitale", "km": 290},
	&"kitale_north": {"from": &"kitale", "end": Vector2(3071.2, -2517.5), "to": &"lodwar", "by": &"lodwar_south",
		"road": "The highway by Kapenguria and the Marich Pass to Lodwar", "km": 290},
	&"marsabit_south": {"from": &"marsabit", "end": Vector2(-3071.4, 466.6), "to": &"ololokwe", "by": &"ololokwe_north",
		"road": "The highway by Laisamis to Ololokwe and Isiolo", "km": 172},
	&"ololokwe_north": {"from": &"ololokwe", "end": Vector2(1535.6, -4095.6), "to": &"marsabit", "by": &"marsabit_south",
		"road": "The highway by Laisamis to Marsabit", "km": 172},
	&"watamu_north": {"from": &"watamu", "end": Vector2(-240.3, -4095.9), "to": &"malindi", "by": &"malindi_south",
		"road": "The coast road to Malindi", "km": 17},
	&"malindi_south": {"from": &"malindi", "end": Vector2(-3071.1, 2224.6), "to": &"watamu", "by": &"watamu_north",
		"road": "The coast road by Gede to Watamu and Kilifi", "km": 17},
	&"watamu_south": {"from": &"watamu", "end": Vector2(-4095.2, -2206.8), "to": &"kilifi", "by": &"kilifi_north",
		"road": "The coast road past the forest to Kilifi", "km": 42},
	&"kilifi_north": {"from": &"kilifi", "end": Vector2(2078.5, -4096.0), "to": &"watamu", "by": &"watamu_south",
		"road": "The coast road past the forest to Watamu and Malindi", "km": 42},
	&"kimana_north": {"from": &"kimana", "end": Vector2(-1890.5, -4094.7), "to": &"salama_emali", "by": &"emali_amboseli",
		"road": "The road over the plains to Emali", "km": 84},
	&"emali_amboseli": {"from": &"salama_emali", "end": Vector2(-2046.6, 5702.6), "to": &"kimana", "by": &"kimana_north",
		"road": "The road by Kimana to Amboseli and Kilimanjaro", "km": 84},
	&"kimana_west": {"from": &"kimana", "end": Vector2(-4093.4, 1819.6), "to": &"amboseli", "by": &"amboseli_east",
		"road": "The road along the foot of Kilimanjaro to Amboseli", "km": 32},
	&"amboseli_east": {"from": &"amboseli", "end": Vector2(4094.9, -2335.8), "to": &"kimana", "by": &"kimana_west",
		"road": "The road by Kimana to Emali", "km": 32},
	&"maralal_south": {"from": &"maralal", "end": Vector2(573.1, 3071.6), "led": true, "to": &"nakuru", "by": &"nakuru_maralal",
		"road": "The highway by Rumuruti and Nyahururu to Nakuru", "km": 215},
	&"nakuru_maralal": {"from": &"nakuru", "end": Vector2(-798.4, -6142.0), "led": true, "to": &"maralal", "by": &"maralal_south",
		"road": "The highway by Nyahururu and Rumuruti to Maralal", "km": 215},
	&"homa_east": {"from": &"mount_homa", "end": Vector2(4094.1, -3665.2), "to": &"kisumu", "by": &"kisumu_homa",
		"road": "The road by Kendu Bay and Ahero to Kisumu", "km": 92},
	&"kisumu_homa": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"mount_homa", "by": &"homa_east",
		"road": "The road by Ahero and Kendu Bay to Mount Homa", "km": 92},
	&"loitokitok_north": {"from": &"loitokitok", "end": Vector2(1852.6, -4093.1), "to": &"kimana", "by": &"kimana_loitokitok",
		"road": "The road down to Kimana and Emali", "km": 16},
	&"kimana_loitokitok": {"from": &"kimana", "end": Vector2(-1250.2, 4095.4), "to": &"loitokitok", "by": &"loitokitok_north",
		"road": "The road up to Loitokitok at the foot of Kilimanjaro", "km": 16},
	&"eliye_west": {"from": &"eliye", "end": Vector2(-4095.4, 473.0), "to": &"lodwar", "by": &"lodwar_eliye",
		"road": "The sandy road to Lodwar", "km": 62},
	&"lodwar_eliye": {"from": &"lodwar", "end": Vector2(3071.4, -1898.6), "to": &"eliye", "by": &"eliye_west",
		"road": "The road over the plain to Eliye Springs on Lake Turkana", "km": 62},
	&"nyahururu_west": {"from": &"nyahururu", "end": Vector2(-4095.4, 180.5), "to": &"nakuru", "by": &"nakuru_nyahururu",
		"road": "The road down through Subukia to Nakuru", "km": 65},
	&"nakuru_nyahururu": {"from": &"nakuru", "end": Vector2(-798.4, -6142.0), "led": true, "to": &"nyahururu", "by": &"nyahururu_west",
		"road": "The road up through Subukia to Nyahururu", "km": 65},
	&"nyahururu_north": {"from": &"nyahururu", "end": Vector2(-509.9, -4095.7), "led": true, "to": &"maralal", "by": &"maralal_nyahururu",
		"road": "The road north over the Laikipia plains to Maralal", "km": 148},
	&"maralal_nyahururu": {"from": &"maralal", "end": Vector2(573.1, 3071.6), "led": true, "to": &"nyahururu", "by": &"nyahururu_north",
		"road": "The road south through Rumuruti to Nyahururu", "km": 148},
	&"nanyuki_south": {"from": &"nanyuki", "end": Vector2(-1132.4, 4095.7), "to": &"nyeri_muranga", "by": &"nyeri_nanyuki",
		"road": "The road south past Mount Kenya to Nyeri", "km": 58},
	&"nyeri_nanyuki": {"from": &"nyeri_muranga", "end": Vector2(247.9, -6143.0), "led": true, "to": &"nanyuki", "by": &"nanyuki_south",
		"road": "The road north past Mount Kenya to Nanyuki", "km": 58},
	&"nanyuki_east": {"from": &"nanyuki", "end": Vector2(4093.7, -1846.3), "to": &"meru_nithi", "by": &"meru_nanyuki",
		"road": "The road over the shoulder of Mount Kenya through Timau to Meru", "km": 76},
	&"meru_nanyuki": {"from": &"meru_nithi", "end": Vector2(-12.2, -4094.8), "led": true, "to": &"nanyuki", "by": &"nanyuki_east",
		"road": "The road through Timau to Nanyuki", "km": 76},
	&"isiolo_south": {"from": &"isiolo", "end": Vector2(-1349.4, 4094.5), "to": &"meru_nithi", "by": &"meru_isiolo",
		"road": "The highway up to Meru", "km": 55},
	&"meru_isiolo": {"from": &"meru_nithi", "end": Vector2(-12.2, -4094.8), "to": &"isiolo", "by": &"isiolo_south",
		"road": "The highway down to Isiolo", "km": 55},
	&"isiolo_samburu": {"from": &"isiolo", "end": Vector2(1164.7, -4095.4), "led": true, "to": &"samburu", "by": &"samburu_isiolo",
		"road": "The highway to Archers Post and the track to Samburu", "km": 37},
	&"samburu_isiolo": {"from": &"samburu", "end": Vector2(894.6, 4095.7), "to": &"isiolo", "by": &"isiolo_samburu",
		"road": "The track to Archers Post and the road to Isiolo", "km": 37},
	&"isiolo_north": {"from": &"isiolo", "end": Vector2(1164.7, -4095.4), "to": &"ololokwe", "by": &"ololokwe_isiolo",
		"road": "The highway north to Mount Ololokwe", "km": 75},
	&"ololokwe_isiolo": {"from": &"ololokwe", "end": Vector2(409.5, 4094.6), "to": &"isiolo", "by": &"isiolo_north",
		"road": "The highway south to Isiolo", "km": 75},
	&"siaya_east": {"from": &"siaya", "end": Vector2(4093.8, 2396.9), "to": &"kisumu", "by": &"kisumu_siaya",
		"road": "The road by Luanda and Maseno to Kisumu", "km": 70},
	&"kisumu_siaya": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"siaya", "by": &"siaya_east",
		"road": "The road by Maseno and Luanda to Siaya", "km": 70},
	&"siaya_north": {"from": &"siaya", "end": Vector2(-138.7, -4094.2), "to": &"busia", "by": &"busia_siaya",
		"road": "The road by Ugunja and Bumala to Busia", "km": 53},
	&"busia_siaya": {"from": &"busia", "end": Vector2(3070.8, 1841.5), "led": true, "to": &"siaya", "by": &"siaya_north",
		"road": "The highway by Bumala and the road to Siaya", "km": 53},
	&"taveta_east": {"from": &"taveta", "end": Vector2(4095.2, -768.7), "to": &"voi_taru", "by": &"voi_taveta",
		"road": "The highway by Maktau and Mwatate to Voi", "km": 110},
	&"voi_taveta": {"from": &"voi_taru", "end": Vector2(-2046.5, -5534.0), "led": true, "to": &"taveta", "by": &"taveta_east",
		"road": "The highway by Mwatate and Maktau to Taveta", "km": 110},
	&"taveta_north": {"from": &"taveta", "end": Vector2(3180.4, -4093.6), "to": &"loitokitok", "by": &"loitokitok_east",
		"road": "The road below Kilimanjaro to Loitokitok", "km": 80},
	&"loitokitok_east": {"from": &"loitokitok", "end": Vector2(4095.5, 1175.6), "to": &"taveta", "by": &"taveta_north",
		"road": "The road below Kilimanjaro to Taveta", "km": 80},
	&"garissa_west": {"from": &"garissa", "end": Vector2(-4096.0, 1722.0), "to": &"thika_road", "by": &"thika_garissa",
		"road": "The highway by Mwingi to Thika and Nairobi", "km": 330},
	&"thika_garissa": {"from": &"thika_road", "end": Vector2(155.0, -6142.7), "led": true, "to": &"garissa", "by": &"garissa_west",
		"road": "The highway by Mwingi to Garissa", "km": 330},
	&"rumuruti_south": {"from": &"rumuruti", "end": Vector2(-4096.0, 2892.6), "to": &"nyahururu", "by": &"nyahururu_rumuruti",
		"road": "The highway south to Nyahururu", "km": 38},
	&"nyahururu_rumuruti": {"from": &"nyahururu", "end": Vector2(-509.9, -4095.7), "to": &"rumuruti", "by": &"rumuruti_south",
		"road": "The highway north to Rumuruti", "km": 38},
	&"rumuruti_north": {"from": &"rumuruti", "end": Vector2(1116.6, -4095.8), "to": &"maralal", "by": &"maralal_rumuruti",
		"road": "The road north over the Laikipia plains to Maralal", "km": 110},
	&"maralal_rumuruti": {"from": &"maralal", "end": Vector2(573.1, 3071.6), "to": &"rumuruti", "by": &"rumuruti_north",
		"road": "The road south over the Laikipia plains to Rumuruti", "km": 110},
	&"rumuruti_east": {"from": &"rumuruti", "end": Vector2(1795.9, 4094.5), "to": &"nanyuki", "by": &"nanyuki_rumuruti",
		"road": "The murram road past the ranches to Nanyuki", "km": 75},
	&"nanyuki_rumuruti": {"from": &"nanyuki", "end": Vector2(-4095.2, 3253.0), "to": &"rumuruti", "by": &"rumuruti_east",
		"road": "The murram road past the ranches to Rumuruti", "km": 75},
	&"machakos_west": {"from": &"machakos", "end": Vector2(-4093.9, 773.6), "to": &"athi_river", "by": &"athi_machakos",
		"road": "The highway west to Athi River and Nairobi", "km": 40},
	&"athi_machakos": {"from": &"athi_river", "end": Vector2(0.3, 2047.7), "led": true, "to": &"machakos", "by": &"machakos_west",
		"road": "The highway east to Machakos", "km": 40},
	&"machakos_south": {"from": &"machakos", "end": Vector2(-4093.9, 773.6), "led": true, "to": &"salama_emali", "by": &"salama_machakos",
		"road": "By the Mombasa road to Salama", "km": 58},
	&"salama_machakos": {"from": &"salama_emali", "end": Vector2(1.1, -6143.0), "led": true, "to": &"machakos", "by": &"machakos_south",
		"road": "By the Mombasa road to Machakos", "km": 58},
	&"kajiado_north": {"from": &"kajiado", "end": Vector2(4034.1, -4093.2), "to": &"athi_river", "by": &"athi_kajiado",
		"road": "The highway north to Athi River and Nairobi", "km": 50},
	&"athi_kajiado": {"from": &"athi_river", "end": Vector2(0.3, 2047.7), "led": true, "to": &"kajiado", "by": &"kajiado_north",
		"road": "The Namanga road to Kajiado", "km": 50},
	&"kajiado_south": {"from": &"kajiado", "end": Vector2(83.0, 4093.5), "to": &"amboseli", "by": &"amboseli_west",
		"road": "The highway south to Namanga and Amboseli", "km": 150},
	&"amboseli_west": {"from": &"amboseli", "end": Vector2(-4093.7, 1249.0), "to": &"kajiado", "by": &"kajiado_south",
		"road": "The park road west to Namanga and Kajiado", "km": 150},
	&"bomet_south": {"from": &"bomet", "end": Vector2(-822.2, 4094.6), "to": &"narok", "by": &"narok_bomet",
		"road": "The highway southeast to Narok", "km": 88},
	&"narok_bomet": {"from": &"narok", "end": Vector2(-4093.7, 1717.2), "in": [Vector2(-4020.6, 1736.2), Vector2(-3951.4, 1755.5)], "led": true, "to": &"bomet", "by": &"bomet_south",
		"road": "The highway west to Bomet and Kisii", "km": 88},
	&"bomet_west": {"from": &"bomet", "end": Vector2(-4093.7, 505.2), "to": &"kisii", "by": &"kisii_bomet",
		"road": "The highway west to Kisii", "km": 62},
	&"kisii_bomet": {"from": &"kisii", "end": Vector2(4093.9, 3536.7), "to": &"bomet", "by": &"bomet_west",
		"road": "The highway east to Bomet and Narok", "km": 62},
	&"bomet_north": {"from": &"bomet", "end": Vector2(419.2, -4095.8), "to": &"kericho", "by": &"kericho_bomet",
		"road": "The road north through the tea to Kericho", "km": 58},
	&"kericho_bomet": {"from": &"kericho", "end": Vector2(-1033.5, 3070.8), "led": true, "to": &"bomet", "by": &"bomet_north",
		"road": "The road south through the tea to Bomet", "km": 58},
	&"nandi_north": {"from": &"nandi_hills", "end": Vector2(-1936.3, -4095.6), "to": &"eldoret", "by": &"eldoret_nandi",
		"road": "The highway north to Kapsabet and Eldoret", "km": 66},
	&"eldoret_nandi": {"from": &"eldoret", "end": Vector2(-2222.6, 4093.7), "to": &"nandi_hills", "by": &"nandi_north",
		"road": "The highway southwest to Kapsabet and Nandi Hills", "km": 66},
	&"nandi_south": {"from": &"nandi_hills", "end": Vector2(1060.8, 4094.0), "to": &"kisumu", "by": &"kisumu_nandi",
		"road": "The highway down the escarpment to Chemelil and Kisumu", "km": 64},
	&"kisumu_nandi": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "led": true, "to": &"nandi_hills", "by": &"nandi_south",
		"road": "The road east to Chemelil and Nandi Hills", "km": 64},
	&"homa_town_east": {"from": &"homa_bay_town", "end": Vector2(4095.1, -3197.0), "to": &"mount_homa", "by": &"mount_homa_south",
		"road": "The lake road east to Mount Homa and Kendu Bay", "km": 13},
	&"mount_homa_south": {"from": &"mount_homa", "end": Vector2(-1419.4, 4094.1), "to": &"homa_bay_town", "by": &"homa_town_east",
		"road": "The lake road west to Homa Bay", "km": 13},
	&"homa_town_south": {"from": &"homa_bay_town", "end": Vector2(1277.1, 4095.2), "to": &"kisii", "by": &"kisii_homa",
		"road": "The highway south to Rongo and Kisii", "km": 58},
	&"kisii_homa": {"from": &"kisii", "end": Vector2(-4094.3, -895.4), "in": [Vector2(-4075.3, -904.9), Vector2(-4004.0, -914.8)], "led": true, "to": &"homa_bay_town", "by": &"homa_town_south",
		"road": "The highway west to Rongo and Homa Bay", "km": 58},
	&"homa_town_west": {"from": &"homa_bay_town", "end": Vector2(-2032.5, 4095.5), "to": &"ruma", "by": &"ruma_homa",
		"road": "The road southwest to Ruma", "km": 34},
	&"ruma_homa": {"from": &"ruma", "end": Vector2(4094.1, 2668.1), "led": true, "to": &"homa_bay_town", "by": &"homa_town_west",
		"road": "The road northeast to Homa Bay", "km": 34},
	&"wote_west": {"from": &"wote", "end": Vector2(-4094.7, -1328.1), "to": &"machakos", "by": &"machakos_wote",
		"road": "The road west over the hills to Machakos", "km": 76},
	&"machakos_wote": {"from": &"machakos", "end": Vector2(-2254.7, 4095.5), "to": &"wote", "by": &"wote_west",
		"road": "The hill road south to Wote", "km": 76},
	&"wote_south": {"from": &"wote", "end": Vector2(-1088.7, 4094.0), "to": &"salama_emali", "by": &"salama_wote",
		"road": "The road south to Emali", "km": 62},
	&"salama_wote": {"from": &"salama_emali", "end": Vector2(2046.4, 4185.8), "to": &"wote", "by": &"wote_south",
		"road": "The road northeast to Wote", "km": 62},
}
const TITLES: Dictionary = {&"mai_mahiu": "Mai Mahiu", &"mai_mahiu_town": "Mai Mahiu town", &"longonot": "Mount Longonot", &"naivasha": "Lake Naivasha", &"hells_gate": "Hell's Gate", &"nairobi_park": "Nairobi National Park",
	&"nairobi": "Nairobi city centre",
	&"salama_emali": "Salama to Emali",
	&"kibwezi_tsavo": "Kibwezi to Tsavo",
	&"voi_taru": "Voi to Taru",
	&"athi_river": "Athi River",
	&"salgaa": "Salgaa",
	&"meru_nithi": "Meru and Nithi Bridge",
	&"ololokwe": "Mount Ololokwe",
	&"eldoret": "Eldoret",
	&"naivasha_town": "Naivasha town",
	&"iten": "Iten and the Kerio Valley",
	&"kabarnet": "Kabarnet and the Tugen Hills",
	&"menengai": "Menengai Crater",
	&"suswa": "Mount Suswa",
	&"olorgesailie": "Mount Olorgesailie",
	&"karura": "Karura Forest",
	&"kinungi": "Kinungi and the Kinangop edge",
	&"lake_baringo": "Lake Baringo",
	&"bogoria": "Lake Bogoria",
	&"wote": "Wote",
	&"homa_bay_town": "Homa Bay town",
	&"nandi_hills": "Nandi Hills",
	&"bomet": "Bomet",
	&"kajiado": "Kajiado",
	&"machakos": "Machakos",
	&"rumuruti": "Rumuruti",
	&"garissa": "Garissa",
	&"taveta": "Taveta",
	&"siaya": "Siaya",
	&"isiolo": "Isiolo",
	&"nanyuki": "Nanyuki",
	&"nyahururu": "Nyahururu",
	&"eliye": "Eliye Springs",
	&"loitokitok": "Loitokitok",
	&"mount_homa": "Mount Homa",
	&"maralal": "Maralal",
	&"kimana": "Kimana",
	&"watamu": "Watamu",
	&"marsabit": "Marsabit",
	&"lodwar": "Lodwar",
	&"lamu": "Lamu",
	&"kitale": "Kitale",
	&"malindi": "Malindi",
	&"busia": "Busia",
	&"bungoma": "Bungoma",
	&"kakamega_forest": "Kakamega Forest",
	&"kakamega": "Kakamega",
	&"migori": "Migori",
	&"ruma": "Ruma National Park",
	&"kisii": "Kisii",
	&"chyulu": "Chyulu Hills",
	&"mount_kenya": "Mount Kenya",
	&"aberdares": "The Aberdares",
	&"samburu": "Samburu and the Ewaso Ng'iro",
	&"mombasa": "Mariakani and Mombasa",
	&"mombasa_city": "Mombasa city centre",
	&"diani": "Diani Beach",
	&"amboseli": "Amboseli and Kilimanjaro",
	&"taita": "Taita Hills",
	&"shimba": "Shimba Hills",
	&"mara": "Maasai Mara",
	&"kilifi": "Kilifi Creek",
	&"narok": "Narok",
	&"kwale": "Kwale",
	&"ngong_hills": "Ngong Hills",
	&"magadi": "Lake Magadi",
	&"kericho": "Kericho",
	&"nakuru": "Elementaita and Nakuru",
	&"thika_road": "Thika superhighway",
	&"nyeri_muranga": "Nyeri and Murang'a",
	&"kerugoya_embu": "Kerugoya and Embu",
	&"thika_karatina": "Thika road to Karatina",
	&"kisumu": "Kisumu",
	&"homa_bay": "Homa Bay", &"mbita": "Mbita"}

## Longitude and latitude, for the map of the country. Its coast is drawn coarsely: Mombasa stands where the land begins on it.
const WHERE: Dictionary = {&"mai_mahiu": Vector2(36.62, -0.985), &"mai_mahiu_town": Vector2(36.565, -0.975), &"longonot": Vector2(36.485, -0.89), &"naivasha": Vector2(36.435, -0.745), &"hells_gate": Vector2(36.31, -0.90), &"nairobi_park": Vector2(36.80, -1.35),
	&"nairobi": Vector2(36.8222, -1.2856),
	&"salama_emali": Vector2(37.38, -1.99),
	&"kibwezi_tsavo": Vector2(38.17, -2.69),
	&"voi_taru": Vector2(38.57, -3.4),
	&"athi_river": Vector2(36.98, -1.45),
	&"salgaa": Vector2(35.85, -0.205),
	&"meru_nithi": Vector2(37.655, -0.12),
	&"ololokwe": Vector2(37.548, 0.845),
	&"eldoret": Vector2(35.282, 0.512),
	&"naivasha_town": Vector2(36.434, -0.71),
	&"iten": Vector2(35.522, 0.641),
	&"kabarnet": Vector2(35.748, 0.484),
	&"menengai": Vector2(36.079, -0.2),
	&"suswa": Vector2(36.35, -1.15),
	&"olorgesailie": Vector2(36.428, -1.729),
	&"karura": Vector2(36.831, -1.2385),
	&"kinungi": Vector2(36.548, -0.835),
	&"lake_baringo": Vector2(36.009, 0.617),
	&"bogoria": Vector2(36.099, 0.229),
	&"wote": Vector2(37.628, -1.781),
	&"homa_bay_town": Vector2(34.455, -0.535),
	&"nandi_hills": Vector2(35.178, 0.103),
	&"bomet": Vector2(35.342, -0.782),
	&"kajiado": Vector2(36.777, -1.852),
	&"machakos": Vector2(37.273, -1.5135),
	&"rumuruti": Vector2(36.5515, 0.2738),
	&"garissa": Vector2(39.648, -0.4533),
	&"taveta": Vector2(37.677, -3.397),
	&"siaya": Vector2(34.288, 0.061),
	&"isiolo": Vector2(37.582, 0.354),
	&"nanyuki": Vector2(37.073, 0.015),
	&"nyahururu": Vector2(36.365, 0.04),
	&"eliye": Vector2(36.0153, 3.24),
	&"loitokitok": Vector2(37.505, -2.925),
	&"mount_homa": Vector2(34.49191, -0.38048),
	&"maralal": Vector2(36.699, 1.097),
	&"kimana": Vector2(37.5354, -2.7973),
	&"watamu": Vector2(39.9983, -3.33957),
	&"marsabit": Vector2(37.988, 2.3345),
	&"lodwar": Vector2(35.602, 3.115),
	&"lamu": Vector2(40.902, -2.277),
	&"kitale": Vector2(35.0062, 1.0157),
	&"malindi": Vector2(40.1115, -3.2246),
	&"busia": Vector2(34.118, 0.4608),
	&"bungoma": Vector2(34.5606, 0.5635),
	&"kakamega_forest": Vector2(34.87, 0.245),
	&"kakamega": Vector2(34.757, 0.285),
	&"migori": Vector2(34.473, -1.066),
	&"ruma": Vector2(34.26, -0.63),
	&"kisii": Vector2(34.772, -0.6725),
	&"chyulu": Vector2(37.885, -2.662),
	&"mount_kenya": Vector2(37.308, -0.152),
	&"aberdares": Vector2(36.729, -0.4376),
	&"samburu": Vector2(37.5455, 0.5826),
	&"mombasa": Vector2(39.6, -4.02),
	&"mombasa_city": Vector2(39.6826, -4.0458),
	&"diani": Vector2(39.568, -4.287),
	&"amboseli": Vector2(37.262, -2.668),
	&"taita": Vector2(38.366, -3.41),
	&"shimba": Vector2(39.40, -4.235),
	&"mara": Vector2(35.215, -1.445),
	&"kilifi": Vector2(39.842, -3.632),
	&"narok": Vector2(35.871, -1.085),
	&"kwale": Vector2(39.4625, -4.168),
	&"ngong_hills": Vector2(36.64, -1.41),
	&"magadi": Vector2(36.28, -1.88),
	&"kericho": Vector2(35.28, -0.37),
	&"nakuru": Vector2(36.14, -0.33),
	&"thika_road": Vector2(36.945, -1.165),
	&"nyeri_muranga": Vector2(36.948, -0.421),
	&"kerugoya_embu": Vector2(37.389, -0.5475),
	&"thika_karatina": Vector2(37.18, -0.70),
	&"kisumu": Vector2(34.75, -0.10), &"homa_bay": Vector2(34.46, -0.52), &"mbita": Vector2(34.21, -0.42)}
## Places still being made: shown on the map of the country, but nobody can go there yet.
const COMING: Dictionary = {"Karura": Vector2(36.83, -1.24)}
## Where a journey to a place ends, x and z on its map; elsewhere at the start of its trail.
const GOALS: Dictionary = {&"wote": Vector2(-85.3, 78.1), &"homa_bay_town": Vector2(74.0, -705.5), &"nandi_hills": Vector2(683.0, -499.3), &"bomet": Vector2(-1.7, 8.8), &"kajiado": Vector2(282.5, -193.6), &"machakos": Vector2(-703.9, 491.1), &"rumuruti": Vector2(-1578.4, 123.0), &"garissa": Vector2(-10.3, -408.8), &"taveta": Vector2(-14.4, -305.4), &"siaya": Vector2(28.8, 412.0), &"isiolo": Vector2(143.8, -99.5), &"nanyuki": Vector2(288.7, 372.2), &"nyahururu": Vector2(-96.0, 196.0), &"eliye": Vector2(681.7, 283.3), &"loitokitok": Vector2(133.7, -254.1), &"mount_homa": Vector2(-1456.0, 12.6), &"maralal": Vector2(-11.3, 137.2), &"kimana": Vector2(854.9, 1004.4), &"watamu": Vector2(1670.6, 901.4), &"marsabit": Vector2(-58.1, 172.4), &"lodwar": Vector2(284.6, -218.4), &"lamu": Vector2(-90.7, -492.7), &"kitale": Vector2(-1869.4, -1401.1), &"malindi": Vector2(1296.9, 51.1), &"busia": Vector2(-1895.1, -572.1), &"bungoma": Vector2(-250.9, 299.2), &"kakamega_forest": Vector2(822.8, 296.9), &"kakamega": Vector2(-539.3, 266.1), &"migori": Vector2(-238.8, 306.0), &"kisii": Vector2(219.1, 824.5), &"ruma": Vector2(1510.5, 1498.4), &"kwale": Vector2(-906.5, 856.9), &"narok": Vector2(-247.9, 1123.4), &"kilifi": Vector2(577.9, -757.4), &"mara": Vector2(97.1, -439.9), &"shimba": Vector2(419.4, 438.2), &"taita": Vector2(3271.6, -338.3), &"amboseli": Vector2(50.1, -349.6), &"diani": Vector2(-424.1, 4.2), &"samburu": Vector2(637.9, 2321.4), &"aberdares": Vector2(34.3, 756.2), &"mount_kenya": Vector2(-1200.0, 1800.0), &"chyulu": Vector2(304.0, 504.0), &"bogoria": Vector2(-553.0, -60.0), &"olorgesailie": Vector2(904.0, 2261.2), &"suswa": Vector2(2198.8, -3462.3), &"menengai": Vector2(-444.8, 1445.5), &"kinungi": Vector2(411.5, -110.6), &"karura": Vector2(1390.7, -532.3), &"kabarnet": Vector2(-587.9, -939.0), &"naivasha_town": Vector2(-398.0, -990.0), &"eldoret": Vector2(-560.0, -548.0), &"nairobi": Vector2(-6.6, -167.4), &"nakuru": Vector2(-1295.5, 4300.5), &"thika_karatina": Vector2(-232.7, 4700.6), &"nyeri_muranga": Vector2(954.0, -3600.0), &"kerugoya_embu": Vector2(527.0, 3517.0), &"magadi": Vector2(-934.7, 1148.8), &"mombasa": Vector2(612.4, 2013.9), &"mombasa_city": Vector2(-530.0, 65.6), &"meru_nithi": Vector2(-4.5, -1650.2), &"salgaa": Vector2(-76.3, -419.0), &"athi_river": Vector2(46.1, -898.7), &"voi_taru": Vector2(-659.0, -5350.0), &"kibwezi_tsavo": Vector2(-277.0, 4980.0), &"salama_emali": Vector2(560.0, 4300.0), &"mai_mahiu_town": Vector2(1200.0, -190.0), &"longonot": Vector2(1038.0, -1714.0), &"naivasha": Vector2(-1130.0, -760.0), &"ololokwe": Vector2(1197.1, 2301.3), &"iten": Vector2(-1817.6, -3000.7)}
const HARBOUR: StringName = &"kisumu" ## where the boats to the places without a road leave

static var _begin: Dictionary = {} # see _leaving


## Whether only boats go there.
static func by_boat(place: StringName) -> bool:
	return known(place) and not WAYS.values().any(func(way: Dictionary) -> bool: return way["to"] == place)


## The part of a place that somebody there is in. At Mai Mahiu the highway goes round outside the map between
## the top of the escarpment and its foot.
static func side_of(place: StringName, at: Vector3) -> StringName:
	return (&"low" if at.y < FOOT else &"high") if place == &"mai_mahiu" else &""


## The part of a place where one arrives by a way of that place.
static func side_at(way: StringName) -> StringName:
	return WAYS[way].get("side", &"")


## The ways that begin at a place, on that side of it: [place, side]. Put in order once, for a choice on the map asks for them
## thousands of times.
static func _leaving(here: Array) -> Array:
	if _begin.is_empty():
		for way: StringName in WAYS:
			_begin.get_or_add([WAYS[way]["from"], side_at(way)], []).append(way)
	return _begin.get(here, [])


## The ways to take one after the other to get to a place; empty when there is no road.
static func plan(from: StringName, to: StringName, side: StringName = &"", mode: Route.Mode = Route.Mode.FASTEST) -> Array[StringName]:
	var none: Array[StringName] = []
	if from == to:
		return none
	if side == &"" and from == &"mai_mahiu":
		side = &"high"
	var start: Array = [from, side]
	var far: Dictionary = {start: 0}
	var by: Dictionary = {} # [place, side] -> the way that leads there
	var open: Array = [start]
	while not open.is_empty():
		open.sort_custom(func(a: Array, b: Array) -> bool: return far[a] < far[b])
		var here: Array = open.pop_front()
		if here[0] == to:
			var ways: Array[StringName] = []
			while here != start:
				var last: StringName = by[here]
				ways.push_front(last)
				here = [WAYS[last]["from"], side_at(last)]
			return ways
		for way: StringName in _leaving(here):
			var next: Array = [WAYS[way]["to"], side_at(WAYS[way]["by"])]
			var cost: int = far[here] + _dear(way, mode)
			if not far.has(next) or cost < far[next]:
				far[next] = cost
				by[next] = way
				if not open.has(next):
					open.append(next)
	return none


## The kilometres of a way as they count for a choice of roads. "beyond": those of the real road that lie
## inside the map it leads through, made short there (Thika to Karatina), which another road would save.
static func _dear(way: StringName, mode: Route.Mode) -> int:
	var km: int = WAYS[way]["km"] + WAYS[way].get("beyond", 0)
	if WAYS[way].has("plain") and mode in [Route.Mode.SCENIC, Route.Mode.OFF_ROAD]:
		km += 60
	if not WAYS[way].has("dirt"):
		return km
	if mode == Route.Mode.OFF_ROAD:
		return km if WAYS[way]["dirt"] else km + 500
	return km + 500 if WAYS[way]["dirt"] else km


static func km_of(ways: Array[StringName]) -> int:
	var km: int = 0
	for way: StringName in ways:
		km += int(WAYS[way]["km"])
	return km


static func known(place: StringName) -> bool:
	return TITLES.has(place)


static func title(place: StringName) -> String:
	return TITLES.get(place, "")


## Places by the lake are walked and sailed in.
static func by_the_lake(place: StringName) -> bool:
	return Landings.ALL.has(place)


## The way somebody at `at` who moves with `velocity` is about to leave by, or &"".
static func ahead(place: StringName, at: Vector3, velocity: Vector3) -> StringName:
	var flat := Vector2(at.x, at.z)
	var going := Vector2(velocity.x, velocity.z)
	var best: StringName = &""
	var least: float = WARN
	for way: StringName in WAYS:
		if WAYS[way]["from"] != place or WAYS[way].has("led"):
			continue
		var end: Vector2 = WAYS[way]["end"]
		if WAYS[way].has("inside") and (flat - end).dot(outward(end)) > PAST:
			continue
		if flat.distance_to(end) < least and going.dot(outward(end)) > 1.5:
			least = flat.distance_to(end)
			best = way
	return best


## Whether that one has come to the end of the road.
static func leaves(way: StringName, at: Vector3, half_size: Vector2) -> bool:
	var end: Vector2 = WAYS[way]["end"]
	var out: Vector2 = outward(end)
	var flat := Vector2(at.x, at.z)
	if WAYS[way].has("inside"):
		var past: float = (flat - end).dot(out)
		return past > -EDGE and past < PAST and absf((flat - end).dot(out.orthogonal())) < REACH * 0.5
	return flat.dot(out) > absf(half_size.dot(out)) - EDGE and absf((flat - end).dot(out.orthogonal())) < REACH


## Straight off the map at the edge this end lies on.
static func outward(end: Vector2) -> Vector2:
	# A long, narrow place is also left by its sides, near one of its far corners. Edges lie at whole kilometres of 1024 m.
	var by_side: bool = _on_an_edge(end.x) and not _on_an_edge(end.y)
	return Vector2(signf(end.x), 0.0) if by_side or absf(end.x) > absf(end.y) else Vector2(0.0, signf(end.y))


static func _on_an_edge(at: float) -> bool:
	return absf(at) > 512.0 and absf(at - roundf(at / 1024.0) * 1024.0) < 6.0


## Where one comes in by a way: [position, heading], in the left lane and towards the middle of the map.
static func arrival(map: RideMap, way: StringName) -> Array[Vector3]:
	var line: PackedVector2Array = []
	var left: float = WAYS[way].get("inward", INWARD)
	if WAYS[way].has("in"):
		line = PackedVector2Array(WAYS[way]["in"])
		left = 0.0
	else:
		line = _road_at(map, WAYS[way]["end"])
	for n: int in line.size() - 1:
		var step: Vector2 = line[n + 1] - line[n]
		if step.length() < 0.01:
			continue
		if step.length() >= left:
			var heading: Vector2 = step.normalized()
			var at: Vector2 = line[n] + heading * left + Vector2(heading.y, -heading.x) * _aside(map, WAYS[way]["end"])
			return [map.node.to_global(Vector3(at.x, 0.0, at.y)), Vector3(heading.x, 0.0, heading.y)]
		left -= step.length()
	var spawn: Transform3D = map.spawn_transform()
	return [spawn.origin, -spawn.basis.z]


## Where one leaves by a way: just short of its end, in the lane that goes out. A line to the very end may
## pick the lane that comes in, and lead round some village to get into it.
static func exit(map: RideMap, way: StringName) -> Vector3:
	var end: Vector2 = WAYS[way]["end"]
	var line: PackedVector2Array = _road_at(map, end)
	if line.size() > 1 and not WAYS[way].has("in"):
		var at: Vector2 = line[mini(3, line.size() - 1)]
		var out: Vector2 = (line[0] - at).normalized()
		end = at + Vector2(out.y, -out.x) * _aside(map, end)
	return map.node.to_global(Vector3(end.x, 0.0, end.y))


## How far left of the middle one drives on the road that ends there: of two carriageways, down the middle of one's own.
static func _aside(map: RideMap, end: Vector2) -> float:
	if map.node.has_method(&"roads"):
		for road: Dictionary in map.node.call(&"roads"):
			if int(road.get("lanes", 0)) == 0:
				continue
			for p: Array in [road["points"][0], road["points"][-1]]:
				if Vector2(p[0], p[1]).distance_to(end) < 12.0:
					return float(road["gap"]) * 0.5 + RoadNet.LANE * int(road["lanes"]) * 0.5
	return LANE


## The road that ends there, from its end inwards.
static func _road_at(map: RideMap, end: Vector2) -> PackedVector2Array:
	var roads: Array = map.node.call(&"roads")
	for road: Dictionary in roads:
		var points: Array = (road["points"] as Array).duplicate()
		var last: Array = points[-1]
		if Vector2(last[0], last[1]).distance_to(end) < 8.0:
			points.reverse()
		var first: Array = points[0]
		if Vector2(first[0], first[1]).distance_to(end) < 8.0:
			var line: PackedVector2Array = []
			for point: Array in points:
				line.append(Vector2(point[0], point[1]))
			return line
	return []
