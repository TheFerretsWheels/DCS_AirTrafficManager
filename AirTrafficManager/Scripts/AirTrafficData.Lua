-- Air Traffic Manager | Copyright (c) 2026 TheFerretsWheels
-- Air Traffic Manager Freeware Licence v1.0 | Free distribution with attribution.
-- No sales or paid bundles, including missions and campaigns, without written permission.
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
-- AirTrafficManager reference | DCS 2.9.34.31370 | CAM 2.5.6 | 2026-12-25
-- Catalogue and geometry helpers. No groups spawned. Load using Mission Editor DO SCRIPT FILE.
-- Aircraft IDs are from mod definitions. Livery IDs are exact folder names.
-- All 214 liveries have description.lua; military, government and blank liveries are included.
-- DCS airport names are reference names, not verified in a running mission.
-- Taxiway stems are confirmed local .rn5 files, not necessarily Airbase.getByName values.
-- international = civil or joint-use international airport candidate, not current live service.
-- review = regional, legacy, special-use or ambiguous; leave out of automatic pool.
-- Verify exact runtime names, parking, aircraft compatibility and mission year before use.
-- Livery availability may depend on country; do not treat every livery as civilian.
-- Map keys below are installation folder names; compare env.mission.theatre separately.
-- Sources: local terrain AirfieldsTaxiways and mod Lua/Liveries folders;
-- https://flightcontrol-master.github.io/MOOSE_DOCS_DEVELOP/Documentation/Wrapper.Airbase.html
-- https://wiki.hoggitworld.com/view/Category:Terrain_Information
-- https://github.com/FlightControl-Master/MOOSE/blob/master-ng/Moose%20Development/Moose/Wrapper/Airbase.lua

AirTrafficData = {
    aircraft = {
        ["A_320"] = {
            displayName = "A-320",
            kind = "airliner",
            liveries = {
                "Aeroflot",
                "Aeroflot 1",
                "Air Asia",
                "Air Berlin",
                "Air Berlin FFO",
                "Air Berlin OLT",
                "Air Berlin retro",
                "Air France",
                "Air Moldova",
                "Airbus Neo",
                "Al Maha",
                "Alitalia",
                "American Airlines",
                "British Airways",
                "Cebu Pacific",
                "Clean",
                "Condor",
                "Delta Airlines",
                "Easy Jet",
                "Easy Jet Berlin",
                "Easy Jet w",
                "Edelweiss",
                "Emirates",
                "Etihad",
                "Eurowings",
                "Eurowings BVB09",
                "Eurowings Europa Park",
                "Fly Georgia",
                "Fly Niki",
                "Frontier",
                "German Wings",
                "Gulf Air",
                "Iberia",
                "Iran Air",
                "Jet Blue NY",
                "JetBlue",
                "jetBlue FDNY",
                "Kish Air",
                "Kuwait Airways",
                "Lufthansa",
                "Lufthansa New",
                "MEA",
                "MRTT Canada",
                "MRTT Luftwaffe",
                "Qatar",
                "RAF MPA",
                "RAF VIP",
                "S7",
                "SAS",
                "Saudi Gulf",
                "Saudia",
                "Small Planet",
                "Star Alliance",
                "SWISS",
                "Thomas Cook",
                "Tunis Air",
                "Turkish Airlines",
                "United",
                "Ural Airlines",
                "US Airways",
                "Vietnam Airlines",
                "Virgin",
                "WiZZ",
                "WiZZ Budapest",
                "WOW",
            },
        },
        ["A_330"] = {
            displayName = "A-330",
            kind = "airliner",
            liveries = {
                "Aer Lingus",
                "Aeroflot",
                "Air Canada",
                "Air China",
                "Air Tahiti Nui",
                "AirAsia",
                "Airbus",
                "BOURKHAN",
                "Brussels Airline",
                "Cathay Pacific",
                "CEBU Pacific",
                "China Eastern",
                "Clean",
                "DELTA",
                "DragonAir",
                "Edelweiss",
                "Egypt Air",
                "Emirates",
                "ETIHAD",
                "EVA",
                "FIJI",
                "FinnAir",
                "FrenchBlue",
                "Garude Indunesia",
                "GulfAir",
                "Hainan Airlines",
                "Iberia",
                "IRoI",
                "KLM",
                "LAN Airways",
                "Lion Air PK-LEG",
                "LTU",
                "Lufthansa",
                "NWA",
                "nwaold",
                "Olympic",
                "OmanAir",
                "Orbit",
                "Philipines",
                "Qantas",
                "Qatar",
                "RAF Voyager",
                "Singapore",
                "Skyteam",
                "Srilankan",
                "Star Aliance",
                "Swiss",
                "Thomas Cook",
                "Turkish Airlines",
                "US Airways",
                "Virgin Atlantic",
                "WorldTrave",
            },
        },
        ["A_380"] = {
            displayName = "A-380",
            kind = "airliner",
            liveries = {
                "Air France",
                "BA",
                "China Southern",
                "Clean",
                "Emirates",
                "KA",
                "LH",
                "LHF",
                "Qantas Airways",
                "QTR",
                "SA",
                "TA",
            },
        },
        ["B_727"] = {
            displayName = "B-727",
            kind = "airliner",
            liveries = {
                "AEROFLOT",
                "Air France",
                "Alaska",
                "Alitalia",
                "American Airlines",
                "Clean",
                "Delta Airlines",
                "Delta Airlines OLD",
                "FedEx",
                "Hapag Lloyd",
                "Lufthansa",
                "Lufthansa Oberhausen Old",
                "Northwest",
                "Pan Am",
                "Singapore Airlines",
                "Southwest",
                "UNITED",
                "UNITED Old",
                "ZERO G",
            },
        },
        ["B_737"] = {
            displayName = "B-737",
            kind = "airliner",
            liveries = {
                "Air Algerie",
                "Air Berlin",
                "Air France",
                "airBaltic",
                "Airzena",
                "AM",
                "American_Airlines",
                "British Airways",
                "C40s",
                "Clean",
                "Disney",
                "EA",
                "easyJet",
                "FINNAIR",
                "HARIBO",
                "JA",
                "Jet2",
                "kulula",
                "LH",
                "Lufthansa BA",
                "Lufthansa KR",
                "OLD_BA",
                "OMAN AIR",
                "P8 RAF",
                "P8 USN",
                "PAN AM",
                "Polskie Linie Lotnicze LOT",
                "QANTAS",
                "RYANAIR",
                "SouthWest Lone Star",
                "ThomsonFly",
                "TNT",
                "Ukraine Airlines",
                "UPS",
            },
        },
        ["B_747"] = {
            displayName = "B-747",
            kind = "airliner",
            liveries = {
                "AF",
                "AF-One",
                "AI",
                "CP",
                "IM",
                "KLM",
                "LH",
                "NW",
                "PA",
                "QA",
                "TA",
            },
        },
        ["B_757"] = {
            displayName = "B-757",
            kind = "airliner",
            liveries = {
                "AA",
                "BA",
                "C-32",
                "Delta",
                "DHL",
                "easyJet",
                "Swiss",
                "Thomson",
            },
        },
        ["Cessna_210N"] = {
            displayName = "Cessna P210N",
            kind = "general aviation",
            liveries = {
                "Blank",
                "D-EKVW",
                "HellenicAF",
                "Muster",
                "N9572H",
                "SEagle blue",
                "SEagle red",
                "USAF-Academy",
                "V5-BUG",
                "VH-JGA",
            },
        },
        ["DC_10"] = {
            displayName = "DC-10",
            kind = "airliner",
            liveries = {
                "SWISSAIR HB-IHL",
                "SWISSAIR HB-IMC",
                "SWISSAIR HB-IPF",
            },
        },
    },
    terrains = {
        ["Afghanistan"] = {
            airports = {
                {
                    dcsName = "Kabul",
                    name = "Kabul International",
                    icao = "OAKB",
                    taxiwayStem = "Kabul",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Herat",
                    name = "Herat International",
                    icao = "OAHR",
                    taxiwayStem = "Herat",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Kandahar",
                    name = "Kandahar International",
                    icao = "OAKN",
                    taxiwayStem = "Kandahar",
                    category = "international",
                    note = "Shared civil/military infrastructure.",
                },
                {
                    dcsName = "Jalalabad",
                    name = "Jalalabad Airport",
                    icao = "OAJL",
                    taxiwayStem = "Jalalabad",
                    category = "review",
                    note = "Domestic/dual-use; not in the international-only pool.",
                },
            },
        },
        ["Caucasus"] = {
            airports = {
                {
                    dcsName = "Anapa-Vityazevo",
                    name = "Anapa International",
                    icao = "URKA",
                    taxiwayStem = "Anapa",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Batumi",
                    name = "Batumi International",
                    icao = "UGSB",
                    taxiwayStem = "Batumi",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Beslan",
                    name = "Vladikavkaz/Beslan International",
                    icao = "URMO",
                    taxiwayStem = "Beslan",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Krasnodar-Pashkovsky",
                    name = "Krasnodar International",
                    icao = "URKK",
                    taxiwayStem = "Krasnodar_P",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Kutaisi",
                    name = "Kutaisi International",
                    icao = "UGKO",
                    taxiwayStem = "KUTAISI",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Tbilisi-Lochini",
                    name = "Tbilisi International",
                    icao = "UGTB",
                    taxiwayStem = "Lochini",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Mineralnye Vody",
                    name = "Mineralnye Vody International",
                    icao = "URMM",
                    taxiwayStem = "MinVody",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Nalchik",
                    name = "Nalchik Airport",
                    icao = "URMN",
                    taxiwayStem = "Nalchick",
                    category = "review",
                    note = "International designation/service can vary; verify scenario.",
                },
                {
                    dcsName = "Sochi-Adler",
                    name = "Sochi International",
                    icao = "URSS",
                    taxiwayStem = "Sochi",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Gelendzhik",
                    name = "Gelendzhik Airport",
                    icao = "URKG",
                    taxiwayStem = "Gelendzhik",
                    category = "review",
                    note = "Civil regional airport; not assumed international.",
                },
                {
                    dcsName = "Sukhumi-Babushara",
                    name = "Sukhumi/Babushara Airport",
                    icao = "UGSS",
                    taxiwayStem = "Sukhumi",
                    category = "review",
                    note = "Special historical and jurisdictional circumstances; verify scenario.",
                },
            },
        },
        ["Iraq"] = {
            airports = {
                {
                    dcsName = "Baghdad International Airport",
                    name = "Baghdad International",
                    icao = "ORBI",
                    taxiwayStem = "Baghdad_Int._Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Erbil International Airport",
                    name = "Erbil International",
                    icao = "ORER",
                    taxiwayStem = "Erbil_Int._Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Kirkuk International Airport",
                    name = "Kirkuk International",
                    icao = "ORKK",
                    taxiwayStem = "Kirkuk_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Mosul International Airport",
                    name = "Mosul International",
                    icao = "ORBM",
                    taxiwayStem = "Mosul_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Sulaimaniyah International Airport",
                    name = "Sulaymaniyah International",
                    icao = "ORSU",
                    taxiwayStem = "Sulaymaniyah_Int._Airport",
                    category = "international",
                    note = "",
                },
            },
        },
        ["MarianaIslands"] = {
            airports = {
                {
                    dcsName = "Antonio B. Won Pat Intl",
                    name = "Guam International",
                    icao = "PGUM",
                    taxiwayStem = "Antonio_B._Won_Pat_Int_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Rota Intl",
                    name = "Rota International",
                    icao = "PGRO",
                    taxiwayStem = "Rota_Int",
                    category = "international",
                    note = "Smaller aircraft preferred after in-game tests.",
                },
                {
                    dcsName = "Saipan Intl",
                    name = "Saipan International",
                    icao = "PGSN",
                    taxiwayStem = "Saipan_Int",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Tinian Intl",
                    name = "Tinian International",
                    icao = "PGWT",
                    taxiwayStem = "Tinian_Int",
                    category = "international",
                    note = "Smaller aircraft preferred after in-game tests.",
                },
            },
        },
        ["MarianasWWII"] = {
            airports = {
                -- No modern international airports on this WWII scenario map.
            },
        },
        ["PersianGulf"] = {
            airports = {
                {
                    dcsName = "Abu Dhabi Intl",
                    name = "Abu Dhabi/Zayed International",
                    icao = "OMAA",
                    taxiwayStem = "Abu_Dhabi_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Al Ain Intl",
                    name = "Al Ain International",
                    icao = "OMAL",
                    taxiwayStem = "Al_Ain_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Dubai Intl",
                    name = "Dubai International",
                    icao = "OMDB",
                    taxiwayStem = "Dubai_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Al Maktoum Intl",
                    name = "Al Maktoum International",
                    icao = "OMDW",
                    taxiwayStem = "Dubai_World_Central_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Fujairah Intl",
                    name = "Fujairah International",
                    icao = "OMFJ",
                    taxiwayStem = "Fujarirah_AFB",
                    category = "international",
                    note = "Taxiway stem says AFB, but DCS airbase name is civil airport.",
                },
                {
                    dcsName = "Ras Al Khaimah Intl",
                    name = "Ras Al Khaimah International",
                    icao = "OMRK",
                    taxiwayStem = "Ras_Al_Khaimah_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Sharjah Intl",
                    name = "Sharjah International",
                    icao = "OMSJ",
                    taxiwayStem = "Sharjah_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Bandar Abbas Intl",
                    name = "Bandar Abbas International",
                    icao = "OIKB",
                    taxiwayStem = "Bandar_Abbas_airfield",
                    category = "international",
                    note = "Joint-use.",
                },
                {
                    dcsName = "Kish Intl",
                    name = "Kish International",
                    icao = "OIBK",
                    taxiwayStem = "Kish_International_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Qeshm Island",
                    name = "Qeshm International",
                    icao = "OIKQ",
                    taxiwayStem = "Qeshm_Airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Shiraz Intl",
                    name = "Shiraz International",
                    icao = "OISS",
                    taxiwayStem = "Shiraz_AFB",
                    category = "international",
                    note = "Joint-use.",
                },
                {
                    dcsName = "Kerman",
                    name = "Kerman International",
                    icao = "OIKK",
                    taxiwayStem = "Kerman_AFB",
                    category = "review",
                    note = "Civil airport candidate; confirm scenario and modelled facilities.",
                },
                {
                    dcsName = "Bandar Lengeh",
                    name = "Bandar Lengeh Airport",
                    icao = "OIBL",
                    taxiwayStem = "Bandar_Lengeh_Airport",
                    category = "review",
                    note = "Regional airport; verify route and international operation for scenario.",
                },
                {
                    dcsName = "Al-Bateen",
                    name = "Al Bateen Executive Airport",
                    icao = "OMAD",
                    taxiwayStem = "Al_Bateen_Airport",
                    category = "review",
                    note = "Business aviation rather than scheduled airliners.",
                },
                {
                    dcsName = "Khasab",
                    name = "Khasab Airport",
                    icao = "OOKB",
                    taxiwayStem = "Khasab_AFB",
                    category = "review",
                    note = "Regional/dual-use; not assumed international.",
                },
            },
        },
        ["Sinai"] = {
            airports = {
                {
                    dcsName = "Ben-Gurion",
                    name = "Ben Gurion International",
                    icao = "LLBG",
                    taxiwayStem = "Ben Gurion",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Borg El Arab International Airport",
                    name = "Alexandria Borg El Arab International",
                    icao = "HEBA",
                    taxiwayStem = "Borg el Arab Intl",
                    category = "international",
                    note = "Second similar taxiway stem also exists; not counted twice.",
                },
                {
                    dcsName = "Cairo International Airport",
                    name = "Cairo International",
                    icao = "HECA",
                    taxiwayStem = "CairoInternationalAirport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Damascus Intl",
                    name = "Damascus International",
                    icao = "OSDI",
                    taxiwayStem = "DamascusInternationalAirport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Hurghada International Airport",
                    name = "Hurghada International",
                    icao = "HEGN",
                    taxiwayStem = "Hurghada",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Rafic Hariri Intl",
                    name = "Beirut Rafic Hariri International",
                    icao = "OLBA",
                    taxiwayStem = "RaficHaririInternationalAirport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Ramon International Airport",
                    name = "Ramon International",
                    icao = "LLER",
                    taxiwayStem = "Ramon International airport",
                    category = "international",
                    note = "Not Ramon Airbase.",
                },
                {
                    dcsName = "Sharm El Sheikh International Airport",
                    name = "Sharm El Sheikh International",
                    icao = "HESH",
                    taxiwayStem = "Sharm_El_Sheikh_airport",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Taba International Airport",
                    name = "Taba International",
                    icao = "HETB",
                    taxiwayStem = "Taba",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Tabuk",
                    name = "Prince Sultan bin Abdulaziz/Tabuk Airport",
                    icao = "OETB",
                    taxiwayStem = "TabukAirport",
                    category = "international",
                    note = "Joint-use; not Tabuk heli base.",
                },
                {
                    dcsName = "El Arish",
                    name = "El Arish International",
                    icao = "HEAR",
                    taxiwayStem = "ElArish",
                    category = "review",
                    note = "Limited/special-service civilian airport; verify scenario.",
                },
                {
                    dcsName = "St Catherine",
                    name = "St Catherine Airport",
                    icao = "HESC",
                    taxiwayStem = "StCatherine",
                    category = "review",
                    note = "Regional airport; historical/limited civil use.",
                },
                {
                    dcsName = "Ovda",
                    name = "Ovda Airport",
                    icao = "LLOV",
                    taxiwayStem = "Ovda Air Base",
                    category = "review",
                    note = "Former civilian international service; use only for suitable historical scenario.",
                },
                {
                    dcsName = "Sde Dov",
                    name = "Sde Dov Airport",
                    icao = "LLSD",
                    taxiwayStem = "Sde Dov",
                    category = "review",
                    note = "Former civil airport, closed in real life; not an international hub.",
                },
                {
                    dcsName = "Cairo West",
                    name = "Cairo West/Sphinx area",
                    icao = "",
                    taxiwayStem = "CairoWest(Almaza)",
                    category = "review",
                    note = "Do not assume Cairo West military airfield represents Sphinx International; verify in Mission Editor.",
                },
            },
        },
        ["Syria"] = {
            airports = {
                {
                    dcsName = "Beirut-Rafic Hariri",
                    name = "Beirut Rafic Hariri International",
                    icao = "OLBA",
                    taxiwayStem = "Beirut",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Damascus",
                    name = "Damascus International",
                    icao = "OSDI",
                    taxiwayStem = "Damascus",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Ben Gurion",
                    name = "Ben Gurion International",
                    icao = "LLBG",
                    taxiwayStem = "Ben_Gurion",
                    category = "international",
                    note = "Name differs from Sinai.",
                },
                {
                    dcsName = "Larnaca",
                    name = "Larnaca International",
                    icao = "LCLK",
                    taxiwayStem = "Larnaca",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Paphos",
                    name = "Paphos International",
                    icao = "LCPH",
                    taxiwayStem = "Paphos",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Ercan",
                    name = "Ercan International",
                    icao = "LCEN",
                    taxiwayStem = "Ercan",
                    category = "international",
                    note = "Scenario-dependent connectivity.",
                },
                {
                    dcsName = "Aleppo",
                    name = "Aleppo International",
                    icao = "OSAP",
                    taxiwayStem = "Nejrab",
                    category = "international",
                    note = "Taxiway stem differs from DCS name.",
                },
                {
                    dcsName = "Bassel Al-Assad",
                    name = "Latakia/Bassel Al-Assad International",
                    icao = "OSLK",
                    taxiwayStem = "Latakia",
                    category = "international",
                    note = "Joint-use.",
                },
                {
                    dcsName = "Chukurova",
                    name = "Cukurova International",
                    icao = "LTDB",
                    taxiwayStem = "Chukurova",
                    category = "international",
                    note = "Newer Syria map expansion.",
                },
                {
                    dcsName = "Gaziantep",
                    name = "Gaziantep Oguzeli International",
                    icao = "LTAJ",
                    taxiwayStem = "Gaziantep",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Gazipasa",
                    name = "Gazipasa-Alanya Airport",
                    icao = "LTFG",
                    taxiwayStem = "Gazipasa",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Hatay",
                    name = "Hatay International",
                    icao = "LTDA",
                    taxiwayStem = "Hatay",
                    category = "international",
                    note = "",
                },
                {
                    dcsName = "Diyarbakir",
                    name = "Diyarbakir Airport",
                    icao = "LTCC",
                    taxiwayStem = "Diyarbakir",
                    category = "international",
                    note = "Dual-use; verify layout and model suitability.",
                },
                {
                    dcsName = "Konya",
                    name = "Konya Airport",
                    icao = "LTAN",
                    taxiwayStem = "Konya",
                    category = "review",
                    note = "Joint-use real-world airport; DCS depicts Konya Airbase, confirm civil facilities.",
                },
                {
                    dcsName = "Sanliurfa",
                    name = "Sanliurfa Airport",
                    icao = "",
                    taxiwayStem = "Sanliurfa",
                    category = "review",
                    note = "Check whether modelled airport is the current or older field; no ICAO assumed.",
                },
                {
                    dcsName = "Haifa",
                    name = "Haifa Airport",
                    icao = "LLHA",
                    taxiwayStem = "Haifa",
                    category = "review",
                    note = "Regional/international-capable; limited services and small-aircraft suitability.",
                },
                {
                    dcsName = "Amman",
                    name = "Amman Marka Civil Airport",
                    icao = "OJAM",
                    taxiwayStem = "Amman",
                    category = "review",
                    note = "Not Queen Alia International; limited/legacy civil services.",
                },
                {
                    dcsName = "Adana Sakirpasa",
                    name = "Adana Sakirpasa Airport",
                    icao = "LTAF",
                    taxiwayStem = "Adana",
                    category = "review",
                    note = "Former commercial hub; use for historical scenarios; newer Cukurova replaces commercial operation.",
                },
                {
                    dcsName = "Deir ez-Zor",
                    name = "Deir ez-Zor Airport",
                    icao = "OSDZ",
                    taxiwayStem = "Deir_ez_Zor",
                    category = "review",
                    note = "Regional/dual-use; confirm scenario.",
                },
                {
                    dcsName = "Rene Mouawad",
                    name = "Rene Mouawad Airport",
                    icao = "OLKA",
                    taxiwayStem = "Rene_Mouawad",
                    category = "review",
                    note = "Historical/limited civil use; not a regular passenger hub.",
                },
                {
                    dcsName = "Nicosia",
                    name = "Nicosia International Airport",
                    icao = "LCNC",
                    taxiwayStem = "Nicosia",
                    category = "review",
                    note = "Historic airport closed to normal civil traffic; scenario only.",
                },
            },
        },
    },
}
-- Example: AirTrafficData.aircraft["B_737"].liveries[1]
AirTrafficData.terrains.SinaiMap = AirTrafficData.terrains.Sinai
-- Shared by the Mission Editor and the embedded runtime. DCS spells the
-- serialized vertex field "verticies". Coordinates below are horizontal metres.
local G = {}
AirTrafficData.geometry = G

-- Determine which side of a line contains the point.
local function side(a, b, p)
    return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
end

-- Test two boundary segments for intersection.
local function crosses(a, b, c, d)
    return math.max(a.x, b.x) >= math.min(c.x, d.x)
        and math.max(c.x, d.x) >= math.min(a.x, b.x)
        and math.max(a.y, b.y) >= math.min(c.y, d.y)
        and math.max(c.y, d.y) >= math.min(a.y, b.y)
        and side(a, b, c) * side(a, b, d) <= 0
        and side(c, d, a) * side(c, d, b) <= 0
end

-- Reject invalid or infinite numbers.
local function finite(x)
    return type(x) == "number" and math.abs(x) < 1e8
end

-- Validate and translate polygon vertices.
function G.polygon(raw, tx, ty)
    if type(raw) ~= "table" then
        return nil, "missing vertices"
    end

    local v = {}
    for i, p in ipairs(raw) do
        if type(p) ~= "table" or not finite(p.x) or not finite(p.y) then
            return nil, "invalid vertex " .. i
        end

        v[i] = { x = p.x + tx, y = p.y + ty }
    end

    for k in pairs(raw) do
        if type(k) ~= "number" or not v[k] then
            return nil, "invalid vertex list"
        end
    end

    local n = #v
    if n > 1 and v[n].x == v[1].x and v[n].y == v[1].y then
        v[n] = nil
        n = n - 1
    end

    if n < 3 then
        return nil, "needs at least three vertices"
    end

    local area = 0
    for i, a in ipairs(v) do
        local b = v[i % n + 1]
        if a.x == b.x and a.y == b.y then
            return nil, "duplicate vertex " .. i
        end

        area = area + side(v[1], a, b)
        for j = i + 2, n do
            if not (i == 1 and j == n) and crosses(a, b, v[j], v[j % n + 1]) then
                return nil, "crossing edges"
            end
        end
    end

    if math.abs(area) < 0.01 then
        return nil, "zero area"
    end

    return v
end

-- Calculate squared distance to the nearest point on a segment.
local function distance2(p, a, b)
    local x, y = b.x - a.x, b.y - a.y
    local l = x * x + y * y
    local t = l > 0 and math.max(0, math.min(1, ((p.x - a.x) * x + (p.y - a.y) * y) / l)) or 0
    return (p.x - a.x - t * x) ^ 2 + (p.y - a.y - t * y) ^ 2
end

-- An interior start or any edge crossing blocks the leg. For disjoint
-- segments the closest pair includes an endpoint of at least one segment.
function G.margin(a, b, v, pad)
    local inside, dist = false, math.huge
    local c = v[#v]
    for _, d in ipairs(v) do
        if crosses(a, b, c, d) then
            return -pad
        end

        if (c.y > a.y) ~= (d.y > a.y) and a.x < c.x + (d.x - c.x) * (a.y - c.y) / (d.y - c.y) then
            inside = not inside
        end

        dist = math.min(dist, distance2(a, c, d), distance2(b, c, d), distance2(c, a, b), distance2(d, a, b))
        c = d
    end

    return (inside and -1 or 1) * math.sqrt(dist) - pad
end

-- Exact CAM folder aliases. Some abbreviations depend on the airframe.
local airlines = {}

-- LIVERIES AND COALITION ACCESS -----------------------------------------

-- Map airline paint names to DCS countries.
local function register(nation, ids)
    for id in ids:gmatch("[^|]+") do
        airlines[id:lower()] = nation
    end
end

register("FRANCE", "Air France|AF|FrenchBlue|Air Tahiti Nui")
register(
    "UK",
    "BA|OLD_BA|British Airways|easyJet|Easy Jet|Easy Jet w|Thomas Cook|Virgin|Virgin Atlantic|Jet2|ThomsonFly|Thomson"
)
register(
    "GERMANY",
    "LH|LHF|Lufthansa|Lufthansa New|Lufthansa BA|Lufthansa KR|Lufthansa Oberhausen Old|DHL|Air Berlin|Air Berlin FFO|Air Berlin OLT|Air Berlin retro|Condor|Eurowings|Eurowings BVB09|Eurowings Europa Park|German Wings|Hapag Lloyd|LTU|D-EKVW"
)
register(
    "USA",
    "AA|American Airlines|American_Airlines|Alaska|Delta|Delta Airlines|Delta Airlines OLD|FedEx|Frontier|Jet Blue NY|JetBlue|jetBlue FDNY|US Airways|United|United Old|Northwest|NW|NWA|nwaold|PA|Pan Am|Southwest|SouthWest Lone Star|UPS|N9572H|ZERO G"
)
register("UNITED_ARAB_EMIRATES", "Emirates|Etihad")
register("AUSTRALIA", "Qantas|Qantas Airways|QA|VH-JGA")
register("INDIA", "AI")
register("TURKEY", "Turkish Airlines")
register("QATAR", "QTR|Qatar")
register("RUSSIA", "Aeroflot|Aeroflot 1|S7|Ural Airlines")
register("CHINA", "Air China|China Eastern|China Southern|Hainan Airlines|Cathay Pacific|CP|DragonAir")
register("SWITZERLAND", "Edelweiss|Swiss|SWISSAIR HB-IHL|SWISSAIR HB-IMC|SWISSAIR HB-IPF")
register("IRAN", "Iran Air|Kish Air")
register("SAUDI_ARABIA", "Saudia|Saudi Gulf|Al Maha")
register("THE_NETHERLANDS", "KLM")
register("SOUTH_KOREA", "KA")
register("SOUTH_AFRICA", "kulula")
register("FINLAND", "Finnair")
register("PHILIPPINES", "Cebu Pacific|Philipines")
register("OMAN", "OmanAir|OMAN AIR")
register("BAHRAIN", "Gulf Air|GulfAir")
register("GEORGIA", "Airzena|Fly Georgia")
register("MALAYSIA", "Air Asia|AirAsia")
register("INDONESIA", "Garude Indunesia|Lion Air PK-LEG")
register("HUNGARY", "WiZZ|WiZZ Budapest")
for nation, id in pairs({
    ITALY = "Alitalia",
    SPAIN = "Iberia",
    EGYPT = "Egypt Air",
    GREECE = "Olympic",
    UKRAINE = "Ukraine Airlines",
    BELGIUM = "Brussels Airline",
    CANADA = "Air Canada",
    CHILE = "LAN Airways",
    KUWAIT = "Kuwait Airways",
    LEBANON = "MEA",
    TUNISIA = "Tunis Air",
    VIETNAM = "Vietnam Airlines",
    ALGERIA = "Air Algerie",
    AUSTRIA = "Fly Niki",
    POLAND = "Polskie Linie Lotnicze LOT",
}) do
    register(nation, id)
end

-- Prefer the registration country when DCS has it. Fictional paints and
-- unsupported countries use an explicitly neutral mission participant.
local additional = {
    ["B206-L3"] = { Default = "USA", __DCS_DEFAULT__ = "USA" },
    ["Yak-40"] = {
        Aeroflot = "RUSSIA",
        ["Georgian Airlines"] = "GEORGIA",
        ["Olympic Airways"] = "GREECE",
        Ukranian = "UKRAINE",
        ["Algeria GLAM"] = "ALGERIA",
        ["AIR-FRANCE"] = "FRANCE",
        ["PAN AM"] = "USA",
        ["Yak-40 EasyJet"] = "UK",
        ["Yak-40 South-African-Airways"] = "USA",
    },
    A_320 = {
        ["Air Moldova"] = "MOLDOVA",
        ["Airbus Neo"] = "FRANCE",
        ["Easy Jet Berlin"] = "AUSTRIA",
        SAS = "NORWAY",
        ["Small Planet"] = "POLAND",
        ["Star Alliance"] = "TURKEY",
        WOW = "ICELAND",
    },
    A_330 = {
        ["Aer Lingus"] = "IRELAND",
        Airbus = "FRANCE",
        EVA = "TAIWAN",
        FIJI = "FIJI",
        Orbit = false,
        Singapore = "SINGAPORE",
        Skyteam = false,
        Srilankan = "SRI_LANKA",
        ["Star Aliance"] = false,
        WorldTrave = false,
    },
    B_727 = { ["Singapore Airlines"] = "SINGAPORE" },
    B_737 = { Disney = false, HARIBO = "GERMANY", RYANAIR = "IRELAND", TNT = "BELGIUM", airBaltic = "LATVIA" },
    Cessna_210N = { ["SEagle blue"] = false, ["SEagle red"] = false, ["V5-BUG"] = "NAMIBIA" },
}

-- Use the same assignment for editor captions and mission spawns.
function AirTrafficData.liveryCountry(kind, id, ids, neutralProxy)
    local nation = airlines[id:lower()]
    if kind == "B_747" and id == "IM" then
        nation = "UK"
    end

    if id == "TA" then
        nation = ({ A_380 = "THAILAND", B_747 = "TURKEY" })[kind]
    end

    if kind == "A_380" and id:upper() == "SA" then
        nation = "SINGAPORE"
        if not ids[nation] then nation = neutralProxy() end
    end

    local mapped = additional[kind] and additional[kind][id]
    -- Preserve the existing Bell country for its unlabeled civilian schemes.
    if kind == "B206-L3" and not nation and not mapped then
        mapped = "USA"
    end
    if mapped ~= nil then
        nation = mapped and ids[mapped] and mapped or neutralProxy()
    elseif not nation and not (kind == "A_380" and id:upper() == "SA") then
        nation = neutralProxy()
    end

    local meta = AirTrafficData.aircraft[kind]
    if meta and meta.native and not (nation and ids[nation]) then
        nation = neutralProxy() or (ids.USA and "USA" or "RUSSIA")
    end

    return nation
end

-- Editable gaps in seconds, ordered by the number of flights at one station.
AirTrafficData.radioBands = {
    { label = "1 unit", limit = 1, key = "radioGap", low = 10, high = 15 },
    { label = "2-3 units", limit = 3, key = "radioPair", low = 8, high = 12 },
    { label = "4-5 units", limit = 5, key = "radioGroup", low = 5, high = 10 },
    { label = "6+ units", limit = math.huge, key = "radioBusy", low = 3, high = 6 },
}

return AirTrafficData
