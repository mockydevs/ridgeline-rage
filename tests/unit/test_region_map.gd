extends TestCase
## Every place in world/places passes the same checks. One map of each is shared by all tests.

const BYTES: int = 9_500_000 ## for every 4 by 4 km; a town has many roads and a valley its rivers, and each is kept to the metre
const CITY_BYTES: int = 12_000_000 ## the same where the city never ends: along the superhighway, and all over Eldoret, or where a town's streets are cut into steep hills
const APPROVED: Array[StringName] = [&"wote", &"homa_bay_town", &"nandi_hills", &"bomet", &"kajiado", &"machakos", &"rumuruti", &"garissa", &"taveta", &"siaya", &"isiolo", &"nanyuki", &"nyahururu", &"eliye", &"loitokitok", &"mount_homa", &"maralal", &"kimana", &"watamu", &"marsabit", &"lodwar", &"lamu", &"kitale", &"malindi", &"busia", &"bungoma", &"kakamega_forest", &"kakamega", &"migori", &"kisii", &"ruma", &"kwale", &"narok", &"kilifi", &"mara", &"shimba", &"taita", &"amboseli", &"diani", &"samburu", &"aberdares", &"mount_kenya", &"hells_gate", &"nairobi_park", &"mai_mahiu_town", &"longonot", &"naivasha", &"salama_emali", &"kibwezi_tsavo", &"voi_taru", &"athi_river", &"salgaa", &"meru_nithi", &"mombasa", &"ngong_hills", &"magadi", &"kericho", &"nakuru", &"thika_road", &"thika_karatina", &"nyeri_muranga", &"kerugoya_embu", &"nairobi", &"mombasa_city", &"ololokwe", &"iten", &"kabarnet", &"lake_baringo", &"eldoret", &"naivasha_town", &"menengai", &"suswa", &"olorgesailie", &"bogoria", &"chyulu", &"karura", &"kinungi"] ## judged by its pictures, so on the start screen
## Flat survey posts read straight from the SRTM tile, not through the bake (x, metres above sea level, z).
const SURVEY: Dictionary = {
	&"hells_gate": [
		Vector3(235.1, 1982, -1506.6), Vector3(-1929.4, 2012, -1291.6), Vector3(-1713.0, 1953, -861.6),
		Vector3(-1713.0, 1961, -646.6), Vector3(-1929.4, 1970, -431.6), Vector3(1533.9, 2017, -431.6),
		Vector3(-1496.5, 1958, -1.6), Vector3(-197.8, 1738, 858.4),
	],
	&"nairobi_park": [
		Vector3(-535.2, 1659, -1640.8), Vector3(-1184.5, 1653, -903.4), Vector3(-71.4, 1650, -811.2),
		Vector3(670.8, 1648, -258.2), Vector3(-1648.4, 1651, 387.0), Vector3(-164.1, 1641, 479.2),
		Vector3(763.5, 1632, 755.7), Vector3(-999.0, 1638, 1216.6),
	],
	&"mai_mahiu_town": [
		Vector3(1027.7, 1837, -159.4), Vector3(-1291.4, 1805, 700.8), Vector3(-580.2, 1802, 1130.8), Vector3(-703.9, 1826, -528.0), Vector3(1491.6, 1838, 762.2), Vector3(-1693.4, 1824, -435.9), Vector3(-1848.0, 1795, 1714.5), Vector3(-1353.3, 1834, -1142.4),
	],
	&"longonot": [
		Vector3(3829.3, 2101, -778.2), Vector3(3674.6, 2145, -2406.3), Vector3(613.4, 2144, -1976.2), Vector3(2808.8, 2118, -686.0), Vector3(1943.0, 2132, -2744.2), Vector3(3272.7, 2070, 266.3), Vector3(1015.3, 2122, -2836.4), Vector3(2468.7, 2125, -1976.2),
	],
	&"naivasha": [
		Vector3(-439.0, 1902, -1050.4), Vector3(767.0, 1924, 331.9), Vector3(-841.0, 1914, 1652.8), Vector3(-964.6, 1890, -5.9), Vector3(-222.5, 1907, 424.1), Vector3(1230.8, 1950, 1284.2), Vector3(365.0, 1901, -773.9), Vector3(241.3, 1932, 1376.4),
	],
	&"salama_emali": [
		Vector3(1721.8, 1564, -4767.2), Vector3(-1208.6, 1451, -2241.8), Vector3(-1874.3, 1535, -5687.0), Vector3(1452.4, 1577, -2448.3), Vector3(-264.2, 1592, -4561.7), Vector3(-1789.7, 1478, -3938.7), Vector3(-54.3, 1550, -3257.0), Vector3(1574.6, 1545, -3563.4),
	],
	&"kibwezi_tsavo": [
		Vector3(969.0, 906, -3987.7), Vector3(-1862.0, 947, -5906.6), Vector3(-1729.2, 961, -3350.6), Vector3(1738.5, 907, -5992.6), Vector3(-31.5, 931, -5850.5), Vector3(-526.5, 938, -4360.7), Vector3(-1894.5, 959, -4598.9), Vector3(867.5, 921, -5168.6),
	],
	&"voi_taru": [
		Vector3(377.8, 559, -4410.0), Vector3(-1872.4, 567, -5799.7), Vector3(1800.2, 543, -2949.2), Vector3(1470.3, 596, -5714.1), Vector3(144.7, 578, -2807.1), Vector3(-377.0, 564, -5648.7), Vector3(-1485.4, 583, -4529.4), Vector3(1573.4, 574, -4512.5),
	],
	&"athi_river": [
		Vector3(548.7, 1493, -735.1), Vector3(-1794.1, 1529, 1706.3), Vector3(1639.4, 1502, 1840.1), Vector3(-1723.7, 1502, -1819.8), Vector3(-87.1, 1519, 985.9), Vector3(-1526.4, 1506, 80.6), Vector3(1745.3, 1486, 302.6), Vector3(-785.8, 1499, -1063.6),
	],
	&"salgaa": [
		Vector3(1631.8, 1946, -190.0), Vector3(905.5, 1939, 1843.0), Vector3(1803.2, 1942, -1881.6), Vector3(1044.2, 1937, 772.0), Vector3(1115.8, 1937, -1381.8), Vector3(1844.3, 1950, -1090.7), Vector3(1842.1, 1964, 527.6), Vector3(1555.9, 1967, 1258.1),
	],
	&"lake_baringo": [
		Vector3(-2409.2, 1107, -3662.8), Vector3(-955.9, 1135, -2526.4), Vector3(-1914.5, 1124, -1021.3), Vector3(1517.9, 1012, -837.0), Vector3(-2440.1, 1102, 1036.6), Vector3(-2378.3, 1064, 3616.6), Vector3(559.3, 1067, -2710.7), Vector3(126.4, 992, 698.7),
	],
	&"naivasha_town": [
		Vector3(-1003.0, 1895, -1508.0), Vector3(-1647.2, 1885, -374.0), Vector3(1588.2, 1994, 1141.7), Vector3(139.4, 1921, -848.6), Vector3(-1085.3, 1883, 1624.4), Vector3(1141.7, 1949, -1164.9), Vector3(402.2, 1937, 652.5), Vector3(-681.5, 1893, 222.4),
	],
	&"kabarnet": [
		Vector3(-1374.1, 2001, -2025.1), Vector3(1177.3, 2056, -2479.9), Vector3(279.9, 2061, -779.0), Vector3(-3447.6, 1748, 43.1), Vector3(-3355.1, 1524, -2373.9), Vector3(-588.8, 2023, 1895.7), Vector3(994.0, 1870, 2596.7), Vector3(3714.8, 1772, -2629.8),
	],
	&"menengai": [
		Vector3(-1019.0, 1806, -2734.5), Vector3(873.0, 1801, -3348.7), Vector3(207.5, 1841, -1051.9), Vector3(-2675.1, 1993, -519.7), Vector3(-2488.0, 2002, -3205.5), Vector3(-436.6, 2027, 2559.9), Vector3(737.1, 2008, 3506.5), Vector3(2754.7, 1861, -3551.2),
	],
	&"suswa": [
		Vector3(-1379.7, 1820, -2734.5), Vector3(1182.1, 1821, -3348.7), Vector3(281.0, 1841, -1051.9), Vector3(-3622.3, 1871, -519.7), Vector3(-3368.9, 1870, -3205.5), Vector3(-591.2, 1968, 2559.9), Vector3(998.1, 2086, 3506.5), Vector3(2807.5, 1855, -1647.8),
	],
	&"ruma": [
		Vector3(0, 1214, 0), Vector3(3595, 1182, 1322), Vector3(2177, 1195, 2886), Vector3(646, 1199, 3858), Vector3(-718, 1210, 1877), Vector3(1693, 1200, -2259), Vector3(-2265, 1219, 3844), Vector3(-2261, 1240, 2341),
	],
	&"kisii": [
		Vector3(0, 1664, 0), Vector3(223, 1597, -3303), Vector3(2965, 1941, 1755), Vector3(-2334, 1727, 3525), Vector3(-2452, 1614, -732), Vector3(830, 1699, 1503), Vector3(-3799, 1595, -2075), Vector3(1820, 1713, 496),
	],
	&"migori": [
		Vector3(-1335, 1405, 1049), Vector3(-1684, 1405, 2858), Vector3(2098, 1542, -2856), Vector3(-369, 1363, -106), Vector3(2178, 1565, -154), Vector3(418, 1363, 2232), Vector3(-2660, 1398, -2274), Vector3(1690, 1419, 1915),
	],
	&"kakamega": [
		Vector3(1315, 1528, 1943), Vector3(-534, 1543, 1395), Vector3(-2899, 1483, 2778), Vector3(1670, 1546, -464), Vector3(2846, 1542, 1635), Vector3(-885, 1507, -1050), Vector3(-2764, 1476, -661), Vector3(-2809, 1533, -2779),
	],
	&"kakamega_forest": [
		Vector3(-111, 1606, -798), Vector3(-697, 1605, -3508), Vector3(1723, 1615, -450), Vector3(1693, 1621, -2259), Vector3(-1968, 1579, -3843), Vector3(3828, 1624, 2199), Vector3(3590, 1606, -3478), Vector3(-1921, 1590, 924),
	],
	&"bungoma": [
		Vector3(166, 1443, -2456), Vector3(1315, 1424, 1943), Vector3(1816, 1436, -1034), Vector3(-1335, 1422, 1049), Vector3(-83, 1436, -594), Vector3(-2381, 1394, 172), Vector3(-1464, 1428, -2858), Vector3(2846, 1410, 1635),
	],
	&"busia": [
		Vector3(2673, 1204, 983), Vector3(166, 1159, -2456), Vector3(1816, 1208, -1034), Vector3(480, 1194, 2869), Vector3(-1335, 1221, 1049), Vector3(-2381, 1216, 172), Vector3(1868, 1209, 2004), Vector3(-1684, 1194, 2858),
	],
	&"malindi": [
		Vector3(166, 20, -2456), Vector3(-534, 23, 1395), Vector3(-2506, 31, -2638), Vector3(-2899, 33, 2778), Vector3(1212, 11, -141), Vector3(-2275, 28, 1606), Vector3(-885, 21, -1050), Vector3(-1523, 29, 307),
	],
	&"kitale": [
		Vector3(1316, 1880, 1945), Vector3(1817, 1866, -1035), Vector3(-1947, 1857, -2053), Vector3(-14, 1860, -2001), Vector3(-1683, 1859, 1742), Vector3(2099, 1828, -2857), Vector3(2848, 1845, 1636), Vector3(332, 1912, 3),
	],
	&"lamu": [
		Vector3(0, 11, 0), Vector3(2859, 10, -2331), Vector3(-1728, 12, 1993), Vector3(-2249, 9, -460), Vector3(534, 12, 1517), Vector3(2302, 9, -963), Vector3(-684, 12, -1414), Vector3(-1333, 8, 606),
	],
	&"lodwar": [
		Vector3(-83, 498, -594), Vector3(2690, 500, 927), Vector3(1260, 499, -1681), Vector3(-1685, 532, 2860), Vector3(-1943, 499, 1073), Vector3(-2394, 495, -2650), Vector3(2353, 494, -2491), Vector3(48, 522, 2163),
	],
	&"marsabit": [
		Vector3(166, 1322, -2458), Vector3(1085, 1338, -708), Vector3(1316, 1310, 1945), Vector3(-1947, 1308, -2053), Vector3(2099, 1315, -2857), Vector3(336, 1357, 775), Vector3(-1453, 1467, 1048), Vector3(2888, 1285, -426),
	],
	&"watamu": [
		Vector3(1467, 19, -958), Vector3(-702, 12, -3531), Vector3(1705, 16, -2274), Vector3(-3393, 19, -3571), Vector3(-1981, 27, -3869), Vector3(-258, 15, 1184), Vector3(449, 17, 5), Vector3(173, 16, -1470),
	],
	&"kimana": [
		Vector3(-112, 1260, -804), Vector3(-1981, 1227, -3869), Vector3(-3290, 1300, -312), Vector3(3867, 1228, -3154), Vector3(1641, 1263, -191), Vector3(788, 1312, 2766), Vector3(1186, 1253, -1555), Vector3(455, 1284, 1048),
	],
	&"maralal": [
		Vector3(0, 1941, 0), Vector3(481, 1902, 2870), Vector3(829, 1912, 1534), Vector3(-1537, 1941, 1175), Vector3(2034, 1956, 2569), Vector3(1425, 1927, 241), Vector3(-1965, 2123, -1684),
	],
	&"mount_homa": [
		Vector3(-650, 1478, 400), Vector3(300, 1657, 560), Vector3(0, 1479, 2100), Vector3(3000, 1545, 300), Vector3(-1700, 1259, -400), Vector3(1500, 1205, -2300), Vector3(3000, 1310, 3200), Vector3(-3000, 1218, 2500),
	],
	&"loitokitok": [
		Vector3(0, 1777, 0), Vector3(-3000, 2010, 2000), Vector3(-1000, 1961, 3300), Vector3(3000, 1571, -3000), Vector3(-3500, 1709, -2500), Vector3(3300, 1689, 2500), Vector3(1500, 1692, 700),
	],
	&"eliye": [
		Vector3(-3000, 438, 0), Vector3(-2000, 412, -2500), Vector3(0, 409, 0), Vector3(-500, 417, 2500), Vector3(-3200, 441, 3200), Vector3(2500, 378, 3000), Vector3(-900, 408, -1700),
	],
	&"nyahururu": [
		Vector3(-3000, 2391, 0), Vector3(-2500, 2352, 2500), Vector3(0, 2370, 0), Vector3(-900, 2362, -2000), Vector3(2500, 2333, 2500), Vector3(3000, 2436, -500), Vector3(-3200, 2414, -3000),
	],
	&"nanyuki": [
		Vector3(-3000, 1893, 0), Vector3(-2500, 1922, 2500), Vector3(0, 1928, 0), Vector3(-900, 1901, -2000), Vector3(2500, 2008, 2500), Vector3(3000, 1947, -500), Vector3(-3200, 1874, -3000),
	],
	&"isiolo": [
		Vector3(-3000, 1137, 0), Vector3(-2500, 1163, 2500), Vector3(0, 1095, 0), Vector3(-900, 1073, -2000), Vector3(2500, 1138, 2500), Vector3(3000, 1088, -500), Vector3(-3200, 1097, -2000),
	],
	&"siaya": [
		Vector3(-3000, 1266, 0), Vector3(-2500, 1233, 2500), Vector3(0, 1317, 0), Vector3(-900, 1307, -2000), Vector3(2500, 1353, 2500), Vector3(3000, 1308, -500), Vector3(-3200, 1251, -2000),
	],
	&"taveta": [
		Vector3(-3000, 783, 0), Vector3(-2500, 755, 2500), Vector3(0, 770, 0), Vector3(-900, 805, -2000), Vector3(2500, 735, 2500), Vector3(3000, 747, -500), Vector3(-3200, 830, -2000),
	],
	&"garissa": [
		Vector3(3000, 174, 0), Vector3(2500, 154, 2500), Vector3(1000, 160, 0), Vector3(900, 164, -2000), Vector3(2500, 182, -2500), Vector3(-2700, 138, 2500), Vector3(3500, 183, -1000),
	],
	&"rumuruti": [
		Vector3(-3000, 1860, 0), Vector3(-2500, 1840, 2500), Vector3(0, 1827, 0), Vector3(-900, 1864, -2000), Vector3(3000, 1833, 2500), Vector3(3000, 1822, -500), Vector3(-3200, 1867, -2000),
	],
	&"machakos": [
		Vector3(-3000, 1604, 0), Vector3(-2500, 1586, 2500), Vector3(0, 1602, 0), Vector3(0, 1728, -2500), Vector3(3000, 1545, 2500), Vector3(3000, 1982, -1500), Vector3(3500, 1931, -3500),
	],
	&"kajiado": [
		Vector3(-3000, 1704, 0), Vector3(-2500, 1716, 2500), Vector3(0, 1729, 0), Vector3(0, 1685, -2500), Vector3(3000, 1676, 2500), Vector3(3000, 1722, -1500), Vector3(-3500, 1730, -3500),
	],
	&"bomet": [
		Vector3(-3000, 1958, 0), Vector3(-2500, 1915, 2500), Vector3(0, 1958, 0), Vector3(0, 1978, -2500), Vector3(3000, 2000, 2500), Vector3(3000, 1967, -1500), Vector3(-3500, 1959, -3500),
	],
	&"nandi_hills": [
		Vector3(-3000, 2021, 0), Vector3(-2500, 2024, 2500), Vector3(0, 2065, 0), Vector3(0, 1998, -2500), Vector3(3000, 1982, 2500), Vector3(3000, 2044, -1500), Vector3(-3500, 1923, -3500),
	],
	&"homa_bay_town": [
		Vector3(-3000, 1182, 1500), Vector3(-2500, 1193, 2500), Vector3(0, 1191, 0), Vector3(0, 1229, 2500), Vector3(3000, 1205, 2500), Vector3(3000, 1154, -500), Vector3(-1500, 1182, 1000),
	],
	&"wote": [
		Vector3(-3000, 1162, 0), Vector3(-2500, 1149, 2500), Vector3(0, 1134, 0), Vector3(0, 1098, -2500), Vector3(3000, 1098, 2500), Vector3(3000, 1078, -1500), Vector3(-3500, 1156, -3500),
	],
	&"taita": [
		Vector3(2059, 1440, 571), Vector3(-2467, 1143, 3764), Vector3(-3366, 1374, -3304), Vector3(-607, 1615, -2374), Vector3(974, 1569, 3516), Vector3(-421, 1621, 1222), Vector3(3144, 1286, -2560), Vector3(1005, 1511, 2121),
	],
	&"kwale": [
		Vector3(2512, 276, 2004), Vector3(2246, 192, -464), Vector3(-2168, 431, -1551), Vector3(-2334, 407, 2621), Vector3(1045, 223, 1930), Vector3(-2211, 393, -238), Vector3(765, 378, -1529), Vector3(-780, 257, 2812),
	],
	&"narok": [
		Vector3(3595, 1948, 1322), Vector3(2177, 1922, 2886), Vector3(-1795, 1888, 1411), Vector3(-3202, 1940, 231), Vector3(1723, 1925, -450), Vector3(1693, 1977, -2259), Vector3(-2265, 1841, 3844), Vector3(3842, 2003, -3133),
	],
	&"kilifi": [
		Vector3(223, 34, -3303), Vector3(2177, 21, 2886), Vector3(2442, 14, -1391), Vector3(646, 27, 3858), Vector3(-2261, 46, 2341), Vector3(3842, 14, -3133), Vector3(1114, 24, 2061), Vector3(556, 35, -1833),
	],
	&"mara": [
		Vector3(-2873, 1550, -755), Vector3(3706, 1586, 3306), Vector3(-3786, 1581, 3338), Vector3(-3757, 1546, -2085), Vector3(-842, 1556, -402), Vector3(2342, 1594, -871), Vector3(2330, 1572, 2597), Vector3(-2347, 1587, 2743),
	],
	&"shimba": [
		Vector3(-1382, 143, -3397), Vector3(-18, 467, -576), Vector3(-576, 344, 3733), Vector3(1377, 365, 1563), Vector3(-2095, 428, 3795), Vector3(-2870, 160, -2622), Vector3(1966, 411, 137), Vector3(3795, 367, 602),
	],
	&"amboseli": [
		Vector3(-2870, 1130, -3521), Vector3(726, 1128, -3552), Vector3(-3676, 1131, -1072), Vector3(3113, 1131, -1940), Vector3(199, 1129, -421), Vector3(788, 1131, -1661), Vector3(-917, 1130, -1692), Vector3(3423, 1136, 3144),
	],
	&"diani": [
		Vector3(-3838, 47, -3056), Vector3(-1420, 14, 75), Vector3(409, 16, -2560), Vector3(-2009, 11, 1811), Vector3(-1947, 23, -2281), Vector3(-3001, 30, 664), Vector3(254, 18, -1258), Vector3(-1017, 24, -3521),
	],
	&"samburu": [
		Vector3(3733, 862, 1594), Vector3(1997, 863, 2586), Vector3(-1227, 873, 2183), Vector3(75, 886, -638), Vector3(3299, 873, -1692), Vector3(-3366, 955, -3366), Vector3(1005, 866, 1098), Vector3(-1940, 982, -2839),
	],
	&"aberdares": [
		Vector3(-700, 3075, -731), Vector3(-3273, 3180, -2994), Vector3(-3645, 3060, 2493), Vector3(-1723, 3176, -3459), Vector3(-3211, 3073, 44), Vector3(-1878, 3022, 2307), Vector3(-483, 3115, -2467), Vector3(-3459, 3132, -1475),
	],
	&"mount_kenya": [
		Vector3(-2653, 4089, -1134), Vector3(-3521, 4097, 106), Vector3(-204, 4084, -2622), Vector3(2524, 4366, -142), Vector3(-1506, 4022, -3552), Vector3(-2095, 4212, 3454), Vector3(2307, 4218, 2462), Vector3(-1196, 4166, 1780),
	],
	&"chyulu": [
		Vector3(-3379.7, 1884, -2734.5), Vector3(1182.1, 1423, -3348.7), Vector3(3281, 1425, -1051.9), Vector3(-3461.8, 1537, 58.2), Vector3(2368.9, 1347, -3205.5), Vector3(-2591.2, 1419, 2559.9), Vector3(3598.1, 1926, 3206.5), Vector3(1730, 1699, -551.2),
	],
	&"bogoria": [
		Vector3(-3379.7, 1104, -2734.5), Vector3(-2182.1, 1075, -3348.7), Vector3(3281, 1212, -1051.9), Vector3(-3461.8, 1130, 58.2), Vector3(-2368.9, 1078, -1205.5), Vector3(-2591.2, 1147, 2559.9), Vector3(3598.1, 1266, 3206.5), Vector3(3730, 1281, -2551.2),
	],
	&"olorgesailie": [
		Vector3(-1379.7, 1220, -2734.5), Vector3(1182.1, 1601, -3348.7), Vector3(281.0, 1233, -1051.9), Vector3(-3461.8, 870, 58.2), Vector3(-3368.9, 941, -3205.5), Vector3(-591.2, 866, 2559.9), Vector3(998.1, 903, 3506.5), Vector3(3730.0, 1258, -3551.2),
	],
	&"karura": [
		Vector3(-1019.0, 1683, -1304.4), Vector3(-436.6, 1662, 1221.1), Vector3(446.0, 1673, -386.0), Vector3(2754.7, 1644, -1694.0), Vector3(-1846.7, 1702, 304.9), Vector3(1702.7, 1648, 743.4), Vector3(-2532.0, 1717, -1616.4), Vector3(-2858.0, 1706, 1500.5),
	],
	&"kinungi": [
		Vector3(-1019.0, 2456, -2734.5), Vector3(873.0, 2626, -3348.7), Vector3(-2556.5, 2403, 58.2), Vector3(-2488.0, 2398, -3205.5), Vector3(446.0, 2589, -809.2), Vector3(2754.7, 2669, -3551.2), Vector3(2073.4, 2682, -1647.8), Vector3(-1075.0, 2518, 670.1),
	],
	&"eldoret": [
		Vector3(539.0, 2156, -2704.0), Vector3(2270.7, 2156, -2673.3), Vector3(-1347.2, 2095, -922.6), Vector3(1775.9, 2123, -154.7), Vector3(-2676.9, 2109, 3162.5), Vector3(-1780.1, 2134, -3779.1), Vector3(-1378.1, 2106, 736.1), Vector3(198.9, 2116, 1596.1),
	],
	&"iten": [
		Vector3(-2696.4, 2331, -3586.5), Vector3(-2789.2, 2370, -23.3), Vector3(-1923.4, 2389, -2020.0), Vector3(735.9, 1960, 1082.5), Vector3(1045.2, 1978, -3463.7), Vector3(-1521.4, 2372, 2065.4), Vector3(-2047.0, 2367, 3478.4), Vector3(1292.5, 1959, -1897.1),
	],
	&"ololokwe": [
		Vector3(2789.2, 992, -153.6), Vector3(2449.0, 957, 3594.0), Vector3(1057.5, 1034, 184.3), Vector3(1830.6, 1000, 1720.2), Vector3(2758.2, 948, -3532.6), Vector3(6.2, 1063, -1044.4), Vector3(1892.4, 1008, -2273.2), Vector3(841.1, 1036, 2887.5),
	],
	&"meru_nithi": [
		Vector3(-1371.0, 1688, -2483.4), Vector3(1845.6, 1506, -1690.5), Vector3(1162.8, 1602, -3410.8), Vector3(-706.6, 1718, -3914.1), Vector3(121.4, 1599, -2429.1), Vector3(949.4, 1503, -944.1), Vector3(-1725.2, 1748, -3676.2), Vector3(-1459.9, 1648, -1455.7),
	],
	&"mombasa": [
		Vector3(1266.2, 29, 1037.5), Vector3(-1514.7, 17, 5406.5), Vector3(1862.5, 25, 4501.1), Vector3(-1879.9, 5, 1820.0), Vector3(-133.6, 22, 3412.3), Vector3(-668.0, 12, 64.0), Vector3(306.0, 20, 5476.7), Vector3(-1857.3, 6, 3661.2),
	],
	&"ngong_hills": [
		Vector3(1672.0, 1930, 5937.2), Vector3(-554.3, 1997, 5845.1), Vector3(1393.7, 1927, 4646.8), Vector3(651.6, 2004, 5937.2), Vector3(1393.7, 1936, 5568.5), Vector3(1672.0, 1932, 4738.9), Vector3(1301.0, 1916, 4923.3), Vector3(929.9, 1999, 5937.2),
	],
	&"magadi": [
		Vector3(1200.2, 627, -79.5), Vector3(-1768.3, 609, 1303.5), Vector3(-1119.0, 609, -1554.6), Vector3(1849.5, 707, 1856.7), Vector3(1756.8, 670, -1831.2), Vector3(-5.8, 610, 1672.3), Vector3(-933.4, 611, 12.7), Vector3(87.0, 609, -909.2),
	],
	&"kericho": [
		Vector3(516.7, 1997, -1182.1), Vector3(-1386.4, 2020, 2890.3), Vector3(1881.9, 1975, 2292.7), Vector3(-1896.2, 2026, -1907.5), Vector3(-1869.9, 2026, 520.1), Vector3(177.3, 1969, 1291.4), Vector3(1855.6, 1975, -134.8), Vector3(-411.3, 2024, -2654.9),
	],
	&"nakuru": [
		Vector3(845.7, 1775, -3774.2), Vector3(1251.3, 1768, 1629.6), Vector3(1603.1, 1774, -3681.5), Vector3(1636.3, 1767, 2031.2), Vector3(780, 1774, -4959.8), Vector3(1836, 1767, 895), Vector3(1429.1, 1774, -2310.8), Vector3(1692, 1771, 3026.7),
	],
	&"thika_road": [
		Vector3(1277.3, 1521, -1163.9), Vector3(-855.6, 1548, 1214.6), Vector3(-1725.4, 1537, -4118.9), Vector3(664.7, 1539, 1784.3), Vector3(289.5, 1519, -2178.7), Vector3(1856.7, 1539, 3285.2), Vector3(1466, 1513, -4448.4), Vector3(1794, 1532, 991.5),
	],
	&"kerugoya_embu": [
		Vector3(-1860.9, 1277, 4736.3), Vector3(-350.2, 1562, -5145.9), Vector3(-1516.2, 1523, -4201.6), Vector3(-754.3, 1464, -2709.6), Vector3(-444.5, 1411, -875.9), Vector3(633.9, 1532, -3868.1), Vector3(-1874.5, 1585, -5834.7), Vector3(1298.5, 1441, -1209.9),
	],
	&"nyeri_muranga": [
		Vector3(1252.7, 1535, -5425.9), Vector3(1753.5, 1498, -1996.3), Vector3(-1883.2, 1541, 5769.5), Vector3(-113.8, 1563, -4658.3), Vector3(1319.6, 1521, -3871.8), Vector3(-1599.5, 1619, -3935.6), Vector3(83.7, 1577, -2625.0), Vector3(-1519.2, 1610, -1699.5),
	],
	&"thika_karatina": [
		Vector3(-1159, 1496, -2846.8), Vector3(-1432.8, 1491, 1286.4), Vector3(-1664.8, 1510, 2804.7), Vector3(1491.8, 1512, -3410.7), Vector3(833.2, 1490, 1106.8), Vector3(-130.9, 1542, 4656.8), Vector3(-1697.6, 1492, -3084.5), Vector3(474.4, 1483, -102.1),
	],
}
const CENTRES: Dictionary = {&"wote": Vector2(-1.781, 37.628), &"homa_bay_town": Vector2(-0.535, 34.455), &"nandi_hills": Vector2(0.103, 35.178), &"bomet": Vector2(-0.782, 35.342), &"kajiado": Vector2(-1.852, 36.777), &"machakos": Vector2(-1.5135, 37.273), &"rumuruti": Vector2(0.2738, 36.5515), &"garissa": Vector2(-0.4533, 39.648), &"taveta": Vector2(-3.397, 37.677), &"siaya": Vector2(0.061, 34.288), &"isiolo": Vector2(0.354, 37.582), &"nanyuki": Vector2(0.015, 37.073), &"nyahururu": Vector2(0.04, 36.365), &"eliye": Vector2(3.24, 36.0153), &"loitokitok": Vector2(-2.925, 37.505), &"mount_homa": Vector2(-0.38048, 34.49191), &"maralal": Vector2(1.097, 36.699), &"kimana": Vector2(-2.7973, 37.5354), &"watamu": Vector2(-3.33957, 39.9983), &"marsabit": Vector2(2.3345, 37.988), &"lodwar": Vector2(3.115, 35.602), &"lamu": Vector2(-2.277, 40.902), &"kitale": Vector2(1.0157, 35.0062), &"malindi": Vector2(-3.2246, 40.1115), &"busia": Vector2(0.4608, 34.118), &"bungoma": Vector2(0.5635, 34.5606), &"kakamega_forest": Vector2(0.245, 34.87), &"kakamega": Vector2(0.285, 34.757), &"migori": Vector2(-1.066, 34.473), &"kisii": Vector2(-0.6725, 34.772), &"ruma": Vector2(-0.63, 34.26), &"kwale": Vector2(-4.168, 39.4625), &"narok": Vector2(-1.085, 35.871), &"kilifi": Vector2(-3.632, 39.842), &"mara": Vector2(-1.445, 35.215), &"shimba": Vector2(-4.235, 39.4), &"taita": Vector2(-3.405, 38.335), &"amboseli": Vector2(-2.668, 37.262), &"diani": Vector2(-4.29, 39.59), &"samburu": Vector2(0.5826, 37.5455), &"aberdares": Vector2(-0.4376, 36.729), &"mount_kenya": Vector2(-0.152, 37.308), &"chyulu": Vector2(-2.662, 37.885), &"bogoria": Vector2(0.229, 36.099), &"menengai": Vector2(-0.2, 36.079), &"suswa": Vector2(-1.15, 36.35), &"olorgesailie": Vector2(-1.7287, 36.428), &"kinungi": Vector2(-0.835, 36.548), &"karura": Vector2(-1.2385, 36.8310), &"kabarnet": Vector2(0.4840, 35.7480), &"naivasha_town": Vector2(-0.7262, 36.4355), &"eldoret": Vector2(0.51249, 35.28238), &"lake_baringo": Vector2(0.61743, 36.00942), &"kerugoya_embu": Vector2(-0.52872, 37.31146), &"nyeri_muranga": Vector2(-0.46255, 36.95227), &"iten": Vector2(0.6409, 35.522), &"ololokwe": Vector2(0.845, 37.548), &"hells_gate": Vector2(-0.92307, 36.32011), &"nairobi_park": Vector2(-1.35983, 36.84147),
	&"mai_mahiu_town": Vector2(-0.98394, 36.574655), &"longonot": Vector2(-0.90426, 36.4656), &"naivasha": Vector2(-0.757, 36.437), &"salama_emali": Vector2(-2.02089, 37.37953), &"kibwezi_tsavo": Vector2(-2.6924, 38.16546), &"voi_taru": Vector2(-3.55793, 38.75012), &"athi_river": Vector2(-1.44254, 36.98399), &"salgaa": Vector2(-0.20688, 35.84898), &"meru_nithi": Vector2(0.02656, 37.6608), &"mombasa": Vector2(-4.03048, 39.65114), &"ngong_hills": Vector2(-1.40826, 36.6497), &"magadi": Vector2(-1.891, 36.297), &"kericho": Vector2(-0.36515, 35.27088), &"nakuru": Vector2(-0.30288, 36.12002), &"thika_road": Vector2(-1.16549, 36.95288), &"thika_karatina": Vector2(-0.66022, 37.21201)} ## latitude, longitude
## Places with streets of houses and with traffic.
const NO_CARS: Array[StringName] = [&"lamu"] ## towns whose streets are lanes for people, donkeys and a bike
const HOUSES: Array[StringName] = [&"wote", &"homa_bay_town", &"nandi_hills", &"bomet", &"kajiado", &"machakos", &"rumuruti", &"garissa", &"taveta", &"siaya", &"isiolo", &"nanyuki", &"nyahururu", &"eliye", &"loitokitok", &"mount_homa", &"maralal", &"kimana", &"watamu", &"marsabit", &"lodwar", &"lamu", &"kitale", &"malindi", &"busia", &"bungoma", &"kakamega", &"migori", &"kisii", &"kwale", &"narok", &"kilifi", &"mara", &"taita", &"diani", &"kinungi", &"karura", &"kabarnet", &"naivasha_town", &"eldoret", &"lake_baringo", &"iten", &"mai_mahiu_town", &"longonot", &"naivasha", &"kericho", &"mombasa", &"salgaa", &"voi_taru", &"kibwezi_tsavo", &"salama_emali", &"ngong_hills", &"nakuru", &"thika_road", &"thika_karatina", &"nyeri_muranga", &"kerugoya_embu"]
## Small towns have as many houses as really stand there: at least so many, and so many shops.
const SMALL_TOWNS: Dictionary = {&"eliye": [600, 10], &"lake_baringo": [300, 20], &"mara": [1200, 30]}
## Where the main road itself is of earth ("gravel" in place.json): traffic knows it as a side road.
const EARTH_ROADS: Array[StringName] = [&"mara"]
## Somewhere the ground beside the trail must stand as a cliff: metres of climb within 330 m.
const WALLS: Dictionary = {&"hells_gate": [[&"narrows", 110.0], [&"red_walls", 140.0]]}

## Every check that needs a place built. They run place by place, so that never more than one is in memory:
## each takes one to two gigabytes.
const CHECKS: Array[StringName] = [&"_heights_follow_the_survey", &"_place_knows_where_it_is_in_kenya", &"_collision_matches_queries",
		&"_trail_can_be_ridden", &"_trail_does_not_run_back_on_itself", &"_zones_are_in_order_and_the_finish_is_at_the_end", &"_walls_stand_beside_the_trail",
		&"_tint_stays_near_white", &"_cars_can_get_about", &"_surfaces",
		&"_water_stays_in_the_dams", &"_houses_stand_beside_the_roads", &"_lake_naivasha", &"_lake_baringo",
		&"_the_town_meets_the_escarpment", &"_traffic_on_the_new_roads"]

const SHARES: int = 4

var _only: StringName = &"" ## the place looked at now, or every one
var _built: RegionMap


func _places() -> Array[StringName]:
	if _only != &"":
		return [_only]
	var result: Array[StringName] = []
	for folder: String in DirAccess.get_directories_at(RegionMap.PLACES):
		result.append(StringName(folder))
	check(result.size() >= 1, "there are places")
	return result


## Those of these places that are looked at now.
func _of(ids: Array) -> Array:
	return ids.filter(func(id: StringName) -> bool: return id == _only)


func _map(_id: StringName) -> RegionMap:
	return _built


func _ray(map: RegionMap, x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 4000.0, z), Vector3(x, -500.0, z), 1)
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for attempt: int in 60:
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return NAN
		if map.get_node("Ground").is_ancestor_of(hit["collider"]):
			return (hit["position"] as Vector3).y
		var exclude: Array[RID] = query.exclude
		exclude.append(hit["rid"])
		query.exclude = exclude
	return NAN


## Which share of the places this file looks at: there are too many for one machine. test_region_map_b, _c and _d have the others.
func _share() -> int:
	return 0


func test_every_place() -> void:
	var places: Array[StringName] = _places()
	for list: Array in [WALLS.keys(), HOUSES]:
		for id: StringName in list:
			check(places.has(id), "%s is there" % id)
	var asked: String = OS.get_environment("REGION_PLACE") # while working on one place: only that one
	places.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for n: int in places.size():
		var id: StringName = places[n]
		if (n % SHARES != _share()) if asked == "" else (asked != id or _share() != 0):
			continue
		var start: int = Time.get_ticks_msec()
		_built = RegionMap.new(id)
		tree.root.add_child(_built)
		print("     %s load: %d ms" % [id, Time.get_ticks_msec() - start])
		_built.finish_collision()
		await physics_steps(2)
		_only = id
		for what: StringName in CHECKS:
			await call(what)
		_only = &""
		_built.free()
		await physics_steps(1)


func test_catalog_offers_only_approved_places() -> void:
	for id: StringName in _places():
		var entry: MapCatalog.Info = MapCatalog.info(id)
		check(entry != null, "%s is in the catalog" % id)
		check(entry.listed == APPROVED.has(id) and MapCatalog.all().has(entry) == entry.listed, "%s: offered though not approved, or the other way round" % id)
	check(MapCatalog.all().size() == 2 + APPROVED.size(), "the menu has Mai Mahiu, the approved places and the test park")


func _heights_follow_the_survey() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var zero: float = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("place.json")))["zero"]
		check(SURVEY.has(id), "%s has survey posts to compare with" % id)
		var total: float = 0.0
		for post: Vector3 in SURVEY[id]:
			var height: float = map.height_at(Vector3(post.x, 0.0, post.z)) + zero
			total += absf(height - post.y)
			check_near(height, post.y, 7.0, "%s at %.0f, %.0f" % [id, post.x, post.z])
		check(total / SURVEY[id].size() < 3.0, "%s: mean difference %.2f m" % [id, total / SURVEY[id].size()])


func _place_knows_where_it_is_in_kenya() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var centre: Vector2 = CENTRES[id]
		# A degree on the ground near the equator, from tables.
		var plain := Vector2((centre.y - 37.0) * 111320.0, -centre.x * 110574.0)
		check(map.offset().distance_to(plain) < plain.length() * 0.01, "%s: %s against %s" % [id, map.offset(), plain])
		var extent: Vector2 = map.extent()
		check(int(extent.x) % 1024 == 0 and int(extent.y) % 1024 == 0, "%s measures whole regions" % id)


func _collision_matches_queries() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		var worst_trail: float = 0.0
		var lines: Array[Curve3D] = map.shortcuts()
		lines.append(map.trail())
		for line: Curve3D in lines:
			for n: int in 400:
				var frame: Transform3D = line.sample_baked_with_rotation(rng.randf() * line.get_baked_length())
				var at: Vector3 = frame.origin + frame.basis.x * rng.randf_range(-1.2, 1.2)
				var hit: float = _ray(map, at.x, at.z)
				check(not is_nan(hit), "%s: ray hits at %.1f, %.1f" % [id, at.x, at.z])
				worst_trail = maxf(worst_trail, absf(hit - map.height_at(at)))
		check(worst_trail < 0.02, "%s: worst difference on the trails %.4f m" % [id, worst_trail])
		var worst: float = 0.0
		var reach: Vector2 = map.extent() * 0.5 - Vector2(4.0, 4.0)
		for n: int in 600:
			var at := Vector3(rng.randf_range(-reach.x, reach.x), 0.0, rng.randf_range(-reach.y, reach.y))
			var hit: float = _ray(map, at.x, at.z)
			check(not is_nan(hit), "%s: ray hits at %s" % [id, at])
			worst = maxf(worst, absf(hit - map.height_at(at)))
		check(worst < 0.05, "%s: worst difference anywhere %.4f m" % [id, worst])


func _trail_can_be_ridden() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var trail: Curve3D = map.trail()
		var length: float = trail.get_baked_length()
		check_between(length, 3000.0, 9000.0 * maxf(map.extent().y / 4096.0, 1.0), "%s: trail length" % id)
		var reach: Vector2 = map.extent() * 0.5
		for s: int in range(0, int(length) - 10, 5):
			var a: Vector3 = trail.sample_baked(s)
			var b: Vector3 = trail.sample_baked(s + 10.0)
			check(absf(a.x) < reach.x - 30.0 and absf(a.z) < reach.y - 30.0, "%s: inside at %d m" % [id, s])
			check(absf(a.y - map.height_at(a)) < 0.25, "%s: on the ground at %d m (%.2f)" % [id, s, a.y - map.height_at(a)])
			var slope: float = (b.y - a.y) / Vector2(b.x - a.x, b.z - a.z).length()
			check(absf(slope) < 0.36, "%s: slope %.2f at %d m" % [id, slope, s])
			var side: Vector3 = (b - a).cross(Vector3.UP).normalized() * 1.2
			var tilt: float = absf(map.height_at(a + side) - map.height_at(a - side)) / 2.4
			check(tilt < 0.3, "%s: tilts %.2f across at %d m" % [id, tilt, s])


## Nobody wants to ride the same track there and back. It may cross itself, and share a short stretch.
func _trail_does_not_run_back_on_itself() -> void:
	for id: StringName in _places():
		var trail: Curve3D = (await _map(id)).trail()
		var squares: Dictionary[Vector2i, PackedInt32Array] = {} # the metres along it that lie in each square of 12 m
		var points: PackedVector2Array = []
		for n: int in int(trail.get_baked_length() / 4.0):
			var at: Vector3 = trail.sample_baked(n * 4.0)
			points.append(Vector2(at.x, at.z))
			var square := Vector2i((points[n] / 12.0).floor())
			var there: PackedInt32Array = squares.get(square, PackedInt32Array())
			there.append(n)
			squares[square] = there
		var twice: int = 0
		for n: int in points.size():
			var met: bool = false
			for x: int in range(-1, 2):
				for y: int in range(-1, 2):
					for m: int in squares.get(Vector2i((points[n] / 12.0).floor()) + Vector2i(x, y), PackedInt32Array()):
						met = met or absi(m - n) > 30 and points[m].distance_to(points[n]) < 12.0
			twice += int(met)
		check(twice < points.size() * 0.1, "%s: %d%% of the trail runs back on itself" % [id, twice * 100 / points.size()])


func _zones_are_in_order_and_the_finish_is_at_the_end() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var before: float = -1.0
		for zone: StringName in map.zones():
			var at: Vector3 = map.zone_center(zone)
			check_near(at.y, map.height_at(at), 0.02, "%s: %s on the ground" % [id, zone])
			var along: float = map.trail_progress(at)
			check(along > before, "%s: %s after the one before it" % [id, zone])
			before = along
		check(map.zones()[-1] == &"finish", "%s: finish is last" % id)
		check_between(map.trail().get_baked_length() - before, 15.0, 60.0, "%s: finish near the end" % id)
		var spawn: Transform3D = map.spawn_transform()
		check(map.trail_progress(spawn.origin) < 20.0, "%s: starts at the start" % id)
		check(spawn.basis.y.dot(Vector3.UP) > 0.999, "%s: upright" % id)


func _walls_stand_beside_the_trail() -> void:
	for id: StringName in _of(WALLS.keys()):
		var map: RegionMap = await _map(id)
		for wall: Array in WALLS[id]:
			var at: Vector3 = map.zone_center(wall[0])
			var climb: float = 0.0
			var steepest: float = 0.0
			for n: int in 72:
				var way := Vector3(cos(n * TAU / 72.0), 0.0, sin(n * TAU / 72.0))
				var last: float = at.y
				for d: int in range(4, 332, 4):
					var y: float = map.height_at(at + way * d)
					climb = maxf(climb, y - at.y)
					steepest = maxf(steepest, (y - last) / 4.0)
					last = y
			check(climb > wall[1], "%s, %s: wall of %.0f m" % [id, wall[0], climb])
			check(steepest > tan(deg_to_rad(65.0)), "%s, %s: face of %.0f degrees" % [id, wall[0], rad_to_deg(atan(steepest))])


## The textures have their colour already: a strong tint is what made the first maps look painted.
func _tint_stays_near_white() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var tint: PackedByteArray = map._work._picture("tint.bin", false).get_data()
		var low: int = 255
		for i: int in tint.size():
			if i % 4 != 3:
				low = mini(low, tint[i])
		check(low >= int((0.23 if map._place["ground"].has("lava") else 0.8) * 255.0), "%s: darkest tint %.2f" % [id, low / 255.0])


func test_small_enough_to_ship() -> void:
	for id: StringName in _places():
		var folder: String = RegionMap.PLACES.path_join(id).path_join("map_data")
		var total: int = 0
		for file: String in DirAccess.get_files_at(folder):
			total += FileAccess.get_file_as_bytes(folder.path_join(file)).size()
		var half: Vector2 = MapCatalog.info(id).half_size
		var long: float = maxf(half.x * half.y / (2048.0 * 2048.0), 1.0)
		check_between(total, 1_000_000, int((CITY_BYTES if id in [&"thika_road", &"eldoret", &"naivasha_town", &"athi_river", &"kabarnet", &"migori", &"kakamega", &"busia", &"kitale", &"lodwar", &"siaya"] else BYTES) * long), "%s: bytes of map data" % id)


## A road may end up apart from the rest only when it leaves the place, where it goes on.
func _cars_can_get_about() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var net := RoadNet.new()
		net.build(map.roads(), map.height_at)
		# Where there are only tracks, nobody drives but the player.
		var tracks: bool = map.roads().all(func(road: Dictionary) -> bool: return road["kind"] == "track")
		check(net.lanes.size() > 2 or tracks, "%s: %d lanes" % [id, net.lanes.size()])
		var into: Array[PackedInt32Array] = []
		into.resize(net.lanes.size())
		for lane: RoadNet.Lane in net.lanes:
			for next: int in lane.next:
				into[next].append(lane.id)
			for beside: int in [lane.inner, lane.outer]: # they change lanes
				if beside >= 0:
					into[beside].append(lane.id)
		var best: Dictionary = {}
		for lane: RoadNet.Lane in net.lanes:
			if best.has(lane.id):
				continue
			var reached: Dictionary = {lane.id: true}
			var open: PackedInt32Array = [lane.id]
			while not open.is_empty():
				var from: int = open[-1]
				open.remove_at(open.size() - 1)
				for back: int in into[from]:
					if not reached.has(back):
						reached[back] = true
						open.append(back)
			if reached.size() > best.size():
				best = reached
		var reach: Vector2 = map.extent() * 0.5 - Vector2(12.0, 12.0)
		var apart: int = 0
		for lane: RoadNet.Lane in net.lanes:
			if best.has(lane.id) or lane.node >= 0:
				continue
			apart += 1
			var leaves: bool = false
			for end: Vector3 in [lane.points[0], lane.points[-1]]:
				leaves = leaves or absf(end.x) > reach.x or absf(end.z) > reach.y
			check(leaves, "%s: road at %s goes nowhere" % [id, lane.points[0].round()])
		print("     %s: %d lanes, %d of them on roads joined only outside" % [id, net.lanes.size(), apart])


func _surfaces() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var trail: Curve3D = map.trail()
		var loose: int = 0
		for s: int in range(20, int(trail.get_baked_length()) - 20, 25):
			var at: Vector3 = trail.sample_baked(s)
			check(map.bush_cover(at) == 0.0, "%s: no bush on the trail at %d m" % [id, s])
			if map.surface_at(at).id in [&"loose_dirt", &"gravel", &"hardpack", &"dry_murram"]:
				loose += 1
		check(loose > trail.get_baked_length() / 25.0 * 0.9, "%s: the trail is earth" % id)
		for road: Dictionary in map.roads():
			if road["kind"] == "tertiary":
				var middle: Array = road["points"][road["points"].size() >> 1]
				check(map.surface_at(Vector3(middle[0], 0.0, middle[1])).id == &"tarmac", "%s: paved road" % id)


## Dams hold their water: the ground lies under it inside the shore and over it all round.
func _water_stays_in_the_dams() -> void:
	if _only != &"nairobi_park":
		return
	var map: RegionMap = await _map(&"nairobi_park")
	check(map.ponds().size() == 3, "three dams")
	for pond: Dictionary in map.ponds():
		var ring: PackedVector2Array = pond["ring"]
		var inner: Array[PackedVector2Array] = Geometry2D.offset_polygon(ring, -5.0)
		check(not inner.is_empty(), "some of it is deep")
		for point: Vector2 in inner[0]:
			check(map.height_at(Vector3(point.x, 0.0, point.y)) < pond["level"], "wet inside the shore")
		var dry: int = 0
		var outer: PackedVector2Array = Geometry2D.offset_polygon(ring, 6.0)[0]
		for point: Vector2 in outer:
			dry += 1 if map.height_at(Vector3(point.x, 0.0, point.y)) > pond["level"] else 0
		check(dry >= outer.size() * 0.98, "%d of %d posts round it are dry" % [dry, outer.size()])


## Houses stand clear of whatever wheels use and out of the water, and a car cannot drive through one.
func _houses_stand_beside_the_roads() -> void:
	for id: StringName in _of(HOUSES):
		var map: RegionMap = await _map(id)
		var made: RegionHouses = map.get_node("Houses")
		var least: Array = SMALL_TOWNS.get(id, [800, 50])
		check(made.houses.size() == map.houses().size() and made.houses.size() > least[0], "%s: %d houses" % [id, made.houses.size()])
		var ponds: Array = map.ponds() # once: a great lake has a long shore
		var on_road: int = 0
		var wet: int = 0
		var shops: int = 0
		for house: RegionHouses.House in made.houses:
			shops += 1 if house.shop else 0
			for corner: Vector2 in house.corners():
				var at := Vector3(corner.x, 0.0, corner.y)
				on_road += 1 if map.surface_at(at).id == &"tarmac" else 0
				for pond: Dictionary in ponds:
					wet += 1 if map.height_at(at) < pond["level"] and Geometry2D.is_point_in_polygon(corner, pond["ring"]) else 0
			check(house.inside > house.low and house.inside - house.low < 9.0, "%s: floor over the ground at %s" % [id, house.at])
		check(on_road == 0 and wet == 0, "%s: %d corners on tarmac, %d in water" % [id, on_road, wet])
		check(shops > least[1], "%s: %d shops" % [id, shops])
		var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
		for n: int in range(0, made.houses.size(), 97):
			var house: RegionHouses.House = made.houses[n]
			var middle := Vector3(house.at.x, house.inside + 1.0, house.at.y)
			var out := Vector3(house.out.x, 0.0, house.out.y) * (house.deep * 0.5 + 0.9)
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + out, middle, 1))
			# Its own wall, or in a crowded town that of the house before it.
			check(not hit.is_empty() and (hit["position"] as Vector3).distance_to(middle + out) < 1.0, "%s: a wall at %s" % [id, house.at])


## The lake lies level with its shore and goes on past the edge of the place.
func _lake_naivasha() -> void:
	if _only != &"naivasha":
		return
	var map: RegionMap = await _map(&"naivasha")
	var lakes: Array[Dictionary] = map.ponds().filter(func(pond: Dictionary) -> bool: return pond["lake"])
	check(lakes.size() == 1, "one lake")
	var lake: Dictionary = lakes[0]
	check(Geometry2D.triangulate_polygon(lake["ring"]).size() > 0, "it can be drawn")
	check(Geometry2D.is_point_in_polygon(Vector2(-6000.0, -1000.0), lake["ring"]), "far out it is water still")
	for at: Vector2 in [Vector2(-1700.0, -1000.0), Vector2(-1900.0, 0.0), Vector2(-2000.0, 600.0)]:
		check(map.height_at(Vector3(at.x, 0.0, at.y)) < lake["level"] - 1.0, "deep at %s" % at)
	check(map.height_far(-6000.0, -1000.0) < lake["level"], "and the country out there lies under it")
	var trail: Curve3D = map.trail()
	for s: int in range(0, int(trail.get_baked_length()), 10):
		check(trail.sample_baked(s).y > lake["level"], "the trail is dry at %d m" % s)


## The lake has islands, and the pond close to its shore keeps its bank.
func _lake_baringo() -> void:
	if _only != &"lake_baringo":
		return
	var map: RegionMap = await _map(&"lake_baringo")
	var lake: Dictionary = map.ponds().filter(func(pond: Dictionary) -> bool: return pond["lake"])[0]
	check(map.height_at(Vector3(2568.0, 0.0, -136.0)) > lake["level"], "the small island by the town is dry")
	check(map.height_at(Vector3(2568.0, 0.0, 300.0)) < lake["level"], "and the lake lies round it")
	check(map.height_far(6900.0, 200.0) > lake["level"] + 20.0, "the big island stands far out")
	for pond: Dictionary in map.ponds():
		if pond["lake"]:
			continue
		for point: Vector2 in Geometry2D.offset_polygon(pond["ring"], 5.0)[0]:
			check(map.height_at(Vector3(point.x, 0.0, point.y)) > pond["level"] - 0.1, "the bank of the pond holds at %s" % point)
	var trail: Curve3D = map.trail()
	for s: int in range(0, int(trail.get_baked_length()), 10):
		check(trail.sample_baked(s).y > lake["level"] + 5.0, "the trail is dry at %d m" % s)


## The town's map meets the escarpment's: the road crosses from one to the other at one place and height.
func _the_town_meets_the_escarpment() -> void:
	if _only != &"mai_mahiu_town":
		return
	var town: RegionMap = await _map(&"mai_mahiu_town")
	var above := MaiMahiu.new()
	tree.root.add_child(above)
	var east: float = town.height_at(Vector3(2046.0, 0.0, 489.0))
	var west: float = above.height_at(Vector3(-2046.0, 0.0, 490.0))
	print("     town %.1f m, escarpment %.1f m" % [east + 1160.0, west + 1750.0])
	check_near(east + 1160.0, west + 1750.0, 4.0, "the same height above the sea")
	above.free()


func _traffic_on_the_new_roads() -> void:
	for id: StringName in _of(HOUSES):
		if id in NO_CARS:
			check(not (await _map(id)).has_traffic(), "%s has no cars" % id)
			continue
		var traffic: Traffic = Traffic.for_map(RideMap.new(id, await _map(id)), 0.0)
		check(traffic != null, "%s has traffic" % id)
		if traffic != null:
			var trunk: float = 0.0
			for lane: RoadNet.Lane in traffic.net.lanes:
				trunk += lane.length if lane.kind == (&"unclassified" if id in EARTH_ROADS else &"trunk") else 0.0
			check(trunk > 4000.0, "%s: %.0f m of main road lanes" % [id, trunk])
			traffic.free()
	if _only in [&"ngong_hills", &"mombasa"]:
		_who_comes(_only)
	if _only == &"nairobi_park":
		check(Traffic.for_map(RideMap.new(&"nairobi_park", await _map(&"nairobi_park"))) == null, "none in the park")


## Container lorries go to the harbour, not over the hills to a soda lake.
func _who_comes(id: StringName) -> void:
	var traffic: Traffic = Traffic.for_map(RideMap.new(id, _built), 1.0)
	var long: int = 0
	for n: int in 1000:
		long += 1 if not VehicleKinds.of(traffic._pick(&"trunk")).tows.is_empty() else 0
	print("     %s: %d of 1000 are container lorries" % [id, long])
	if id == &"mombasa":
		check_between(long, 120, 350, "container lorries on the highway to the harbour")
	else:
		check(long < 25, "%d of 1000 are container lorries at %s" % [long, id])
	traffic.free()
