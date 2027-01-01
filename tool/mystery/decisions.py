"""What was settled by hand for the "mystery country" game, and why. None takes the country out of the game: nothing is guessed.

"Second source" is the matching Wikipedia page, read on 2026-12-31 for checking only; nothing is copied from it.
"""

NEAR = 'close to the limit or the sources disagree'

DECISIONS = {
    'mountains': {
        'BRA': (False, 'Pico da Neblina: 3014 m in Natural Earth, 2995 m by the newer survey in the second source'),
    },
    'desert': {  # a named desert of 10,000 square kilometres or more
        'ARG': (None, 'the second source counts the Patagonian and Monte deserts, the zone map does not'),
        'KEN': (None, 'the second source counts the Chalbi desert, the zone map does not'),
        'AZE': (None, 'dry shrubland on the zone map, no named desert in the second source'),
        'MDG': (None, 'spiny thicket on the zone map, no named desert in the second source'),
        'TJK': (None, 'dry shrubland on the zone map, no named desert in the second source'),
        'QAT': (True, 'part of the Arabian desert, all but 8,300 square kilometres of it abroad'),
    },
    'river': {  # longer than 1000 km, in the country or on its border; lengths from the second source
        'GEO': (True, 'Mtkvari, 1515 km'), 'ARM': (True, 'Aras, 1072 km, on the border'),
        'DZA': (None, 'the Draa, 1100 km, is on the border but mostly dry'),
        'MAR': (True, 'Draa, 1100 km'),
        'GTM': (None, 'Usumacinta, about 1000 km'), 'MEX': (True, 'Rio Grande, 3057 km'),
        'TGO': (None, 'Oti, about 900 km, part of the Volta'),
        'RWA': (None, 'the Kagera is counted as the upper Nile'), 'BDI': (None, 'the Kagera is counted as the upper Nile'),
        'TZA': (None, 'the Kagera is counted as the upper Nile'),
        'MWI': (None, 'the Shire is 1200 km only together with the lake'),
        'TJK': (True, 'Amu Darya with the Panj, 2620 km'), 'KGZ': (True, 'Chu, 1067 km'),
        'LVA': (True, 'Daugava, 1020 km'), 'PRT': (True, 'Tagus, 1006 km'), 'ESP': (True, 'Tagus, 1006 km'),
        'GMB': (True, 'Gambia, 1094 km'), 'GUY': (True, 'Essequibo, 1014 km'), 'FRA': (True, 'Rhine, 1233 km'),
        'ECU': (True, 'Putumayo, 2005 km, on the border'), 'IRN': (True, 'Aras, 1072 km, on the border'),
        'CZE': (True, 'Elbe with the Vltava, 1252 km'), 'POL': (True, 'Vistula with the Narew and Bug, 1213 km'),
        'MNG': (True, 'Orkhon, 1124 km'), 'IDN': (True, 'Kapuas, 1143 km'), 'PNG': (True, 'Sepik, 1126 km'),
        'CIV': (True, 'Black Volta, part of the Volta, 1600 km'), 'NPL': (True, 'Ghaghara, 1080 km'),
        'GBR': (False, 'the Severn is 354 km; the map joins two rivers of one name'),
        'BIH': (False, 'Sava, 990 km'), 'SVN': (False, 'Sava, 990 km'), 'BEL': (False, 'Meuse, 950 km'),
        'ERI': (False, 'Tekeze, 608 km'), 'KOR': (False, 'Han, 494 km; the map joins it with a river in China'),
        'CRI': (False, 'San Juan, 192 km; the map joins rivers of one name'),
        'NIC': (False, 'San Juan, 192 km; the map joins rivers of one name'),
        'CHE': (True, 'Rhine, 1233 km'), 'NLD': (True, 'Rhine, 1233 km'), 'MDA': (True, 'Dniester, 1411 km'),
        'CMR': (True, 'Benue, 1400 km'), 'GAB': (True, 'Ogooue, 1200 km'), 'MRT': (True, 'Senegal, 1641 km'),
        'SEN': (True, 'Senegal, 1641 km'), 'TCD': (True, 'Chari, 1400 km'),
        'KEN': (None, 'Tana, 800 to 1000 km'),
    },
    'tropics': {  # dry tropical forest is not on the zone maps; the second source lists where it grows
        'IND': (True, '37% on the zone map and at least 15% more: the dry forests of the Deccan and the Narmada, 492,000 sq km'),
        'KHM': (True, 'Central Indochina dry forests'), 'LKA': (True, 'Sri Lanka dry-zone forests'),
        'SLV': (True, 'Central American dry forests'), 'HND': (True, 'Central American dry forests'),
        'DOM': (True, 'Hispaniolan dry forests'), 'HTI': (True, 'Hispaniolan dry forests'),
        'FJI': (True, 'Fiji tropical dry forests'), 'TLS': (True, 'Timor and Wetar deciduous forests'),
        'TTO': (True, 'Trinidad and Tobago dry forests'), 'BHS': (True, 'Bahamian dry forests'),
        'SWZ': (None, 'savanna just outside the tropics'), 'MEX': (None, '15% on the zone map, up to 56% with what may be dry or pine forest'),
    },
    'equator': {
        'TTO': (False, 'the south of Trinidad is at 10.04 degrees'),
    },
    'people': {
        'HUN': (False, '9.5 million in both'),
        'CUB': (None, '10.9 million in GeoNames, 9.4 in the second source'),
        'SWE': (True, '10.6 million in both'), 'GRC': (True, '10.4 million in both'),
    },
    'seaside': {  # an official capital 15 km from the sea or nearer
        'USA': (False, 'the Potomac at Washington is a river; the open bay is farther than 40 km'),
        'BEN': (None, '15.2 km, and there are two capitals'),
        'BGD': (False, 'the water by Dhaka is a branch of the delta; the sea is much farther'),
    },
    'million': {  # a city with its built-up suburbs; both sources on the same side
        'BDI': (None, NEAR), 'BEN': (None, NEAR), 'CHE': (None, 'Zurich: 0.4 million, above a million only with its region'),
        'CRI': (None, NEAR), 'CZE': (True, 'Prague, 1.4 million'), 'ERI': (None, NEAR), 'FIN': (True, 'Helsinki, 1.36 million'),
        'GAB': (None, NEAR), 'GRC': (True, 'Athens, 3.1 million'), 'GTM': (True, 'Guatemala City, 1.2 million'),
        'HND': (True, 'Tegucigalpa, 1.3 million'), 'JAM': (None, NEAR), 'KGZ': (True, 'Bishkek, 1.12 million in 2025'),
        'KWT': (True, 'Kuwait City, 3.4 million'), 'LBN': (True, 'Beirut'), 'LKA': (True, 'Colombo, 2.3 million'),
        'MNG': (True, 'Ulaanbaatar, 1.8 million in 2025'), 'NIC': (None, NEAR), 'NLD': (True, 'Amsterdam, 1.5 million'),
        'NPL': (None, 'Kathmandu: 0.86 million in the 2021 census, 1.44 in GeoNames'), 'OMN': (True, 'Muscat, 1.7 million'),
        'PAN': (True, 'Panama City, 1.09 million'), 'PRT': (None, 'Lisbon: 0.66 million, above a million only with its region'),
        'QAT': (True, 'Doha, 1.19 million'), 'SLE': (True, 'Freetown, 1.35 million in the 2024 census'),
        'SLV': (True, 'San Salvador, 1.5 million'), 'TJK': (True, 'Dushanbe, 1.23 million in 2024'),
        'TUN': (True, 'Tunis, 1.1 million'), 'LAO': (False, 'Vientiane, 0.84 million'), 'GMB': (None, NEAR),
        'CAF': (False, 'Bangui, 0.81 million'), 'MDA': (False, 'Chisinau, 0.72 million in 2024'), 'LVA': (False, 'Riga, 0.59 million'), 'DJI': (False, 'Djibouti, 0.78 million'),
        'HRV': (False, 'Zagreb, 0.77 million'), 'BIH': (False, 'Sarajevo, 0.28 million'), 'PNG': (False, 'Port Moresby, 0.76 million'),
        'GEO': (True, 'Tbilisi, 1.37 million'), 'IRL': (True, 'Dublin, 1.5 million'), 'TCD': (True, "N'Djamena, 1.4 million"),
    },
    'ocean': {
        'PHL': (None, 'on the Philippine Sea, which is often counted as the ocean itself'),
    },
    'island': {
        'MYS': (None, 'half on the mainland, half on Borneo'),
    },
}

# Out of the game whatever the facts say.
OUT = {
    'ISR': 'the capital is disputed',
    'GNQ': 'the capital is being moved',
    'BEN': 'two capitals and 15.2 km to the sea',
    'BDI': 'two capitals',
}

ISLANDS = """BHS CUB JAM HTI DOM TTO CPV COM MDG MUS GBR IRL ISL CYP LKA IDN PHL JPN TLS PNG SLB VUT FJI NZL WSM BRN
BHR MLT SGP""".split()

# The deserts of the second source with at least 10,000 square kilometres, on the zone map too.
DESERTS = """AFG AGO ARE AUS BWA CHL CHN COL DJI DZA EGY ERI ETH IND IRN IRQ JOR KAZ KWT LBY MAR MEX MLI MNG MRT NAM NER
OMN PAK PER QAT RUS SAU SDN SOM SYR TCD TKM TUN USA UZB VEN YEM ZAF""".split()

CONTINENTS = {
    **{k: ['Europe', 'Asia'] for k in ('GEO', 'ARM', 'AZE', 'TUR', 'RUS', 'KAZ', 'CYP')},
    'EGY': ['Africa', 'Asia'], 'IDN': ['Asia', 'Oceania'], 'MUS': ['Africa'],
}  # fmt: skip

# Bays that are open ocean; a sea is not.
OPEN = {'Bay of Bengal', 'Bay of Biscay', 'Gulf of Guinea', 'Bight of Benin', 'Bight of Biafra', 'Golfo de Panamá'}

# Official capitals where there is more than one, or where the source has an old name.
CAPITALS = {
    'BOL': ['Sucre', 'La Paz'], 'ZAF': ['Pretoria', 'Cape Town', 'Bloemfontein'], 'KAZ': ['Astana'],
    'LKA': ['Sri Jayewardenepura Kotte', 'Colombo'], 'SWZ': ['Mbabane', 'Lobamba'],
}  # fmt: skip

# Capitals without a Georgian name in assets/places.txt; written for GeoClass, for the owner to check.
CAPITAL_NAMES = {
    'Baghdad': 'ბაღდადი', 'Bamako': 'ბამაკო', 'Bangui': 'ბანგი', 'Brazzaville': 'ბრაზავილი', 'Conakry': 'კონაკრი',
    'Dushanbe': 'დუშანბე', 'Guatemala City': 'გვატემალა', 'Honiara': 'ჰონიარა', 'Juba': 'ჯუბა', 'Khartoum': 'ხარტუმი',
    'Kingston': 'კინგსტონი', 'Kuwait City': 'ელ-კუვეიტი', "N'Djamena": 'ნჯამენა', 'Nay Pyi Taw': 'ნეიპიდო',
    'Panama City': 'პანამა', 'Port-Vila': 'პორტ-ვილა', 'Sanaa': 'სანა', 'Santo Domingo': 'სანტო-დომინგო',
    'Sri Jayewardenepura Kotte': 'შრი-ჯაიავარდენეპურა-კოტე', 'Ulan Bator': 'ულან-ბატორი', 'Washington': 'ვაშინგტონი',
}  # fmt: skip

# Borders GeoNames has wrong, both ways; checked with the second source.
NO_BORDER = {frozenset(('USA', 'CUB'))}  # the base at Guantanamo
MORE_BORDERS = {frozenset(('BWA', 'ZMB'))}  # 150 metres at Kazungula
