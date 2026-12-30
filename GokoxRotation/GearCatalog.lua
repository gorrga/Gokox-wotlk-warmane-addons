-- WotLK 3.3.5a, factual item/spell IDs from AzerothCore item_template and
-- wowgaming client-data Spell/SpellItemEnchantment DBC SQL (dbc_sql_v1).
-- Curated offensive trinkets; scripted variable procs explicitly cross-checked.
-- No addon source copied. Unknown gear is never assumed ready or active.
GokoxRotation.GearCatalog={
    [28121]={use=34106,buffs={34106}}, -- Icon of Unyielding Courage
    [28223]={use=34000,buffs={34000}}, -- Arcanist's Stone
    [28288]={use=33807,buffs={33807}}, -- Abacus of Violent Odds
    [29132]={use=35337,buffs={35337}}, -- Scryer's Bloodgem
    [29179]={use=35337,buffs={35337}}, -- Xi'ri's Gift
    [29370]={use=35163,buffs={35163}}, -- Icon of the Silver Crescent
    [29383]={use=35166,buffs={35166}}, -- Bloodlust Brooch
    [32483]={use=40396,buffs={40396}}, -- The Skull of Gul'dan
    [32505]={procs={40477}}, -- Madness of the Betrayer
    [33829]={use=43712,buffs={43712}}, -- Hex Shrunken Head
    [33831]={use=43716,buffs={43716}}, -- Berserker's Call
    [34429]={use=45042,buffs={45044}}, -- Shifting Naaru Sliver
    [35702]={use=46784,buffs={46784}}, -- Figurine - Shadowsong Panther
    [36972]={use=60471,buffs={60471}}, -- Tome of Arcane Phenomena
    [37166]={use=60305,buffs={60305}}, -- Sphere of Red Dragon's Blood
    [37390]={procs={60302},icd=45}, -- Meteorite Whetstone
    [37660]={procs={60479},icd=45}, -- Forge Ember
    [37723]={use=60299,buffs={60299}}, -- Incisor Fragment
    [37873]={use=60480,buffs={60480}}, -- Mark of the War Prisoner
    [38287]={use=51955,buffs={51955}}, -- Empty Mug of Direbrew
    [38288]={use=51954,buffs={51954}}, -- Direbrew Hops
    [38290]={use=51953,buffs={51953}}, -- Dark Iron Smoking Pipe
    [39229]={procs={60492},icd=45}, -- Embrace of the Spider
    [39257]={use=60439,buffs={60439}}, -- Loatheb's Shadow
    [40255]={procs={60494},icd=45}, -- Dying Curse
    [40256]={procs={60437},icd=45}, -- Grim Toll
    [40431]={procs={60314}}, -- Fury of the Five Flights
    [40432]={procs={60486}}, -- Illustration of the Dragon Soul
    [40531]={use=60319,buffs={60319}}, -- Mark of Norgannon
    [40682]={procs={60064},icd=45}, -- Sundial of the Exiled
    [40684]={procs={60065},icd=50}, -- Mirror of Truth
    [42395]={use=56184,buffs={56184}}, -- Figurine - Twilight Serpent
    [42987]={procs={60229,60233,60234,60235},icd=45}, -- Darkmoon Card: Greatness
    [42989]={procs={60196}}, -- Darkmoon Card: Berserker!
    [43573]={procs={58904},icd=50}, -- Tears of Bitter Anguish
    [44073]={procs={59821}}, -- Frenzyheart Insignia of Fury
    [44253]={procs={60229,60233,60234,60235},icd=45}, -- Darkmoon Card: Greatness
    [44254]={procs={60229,60233,60234,60235},icd=45}, -- Darkmoon Card: Greatness
    [44255]={procs={60229,60233,60234,60235},icd=45}, -- Darkmoon Card: Greatness
    [44869]={use=59818,buffs={59821}}, -- Frenzyheart Insignia of Fury
    [44912]={procs={60064},icd=50}, -- Flow of Knowledge
    [44914]={procs={60065},icd=50}, -- Anvil of Titans
    [45131]={procs={63250},icd=50}, -- Jouster's Fury
    [45148]={use=64712,buffs={64712}}, -- Living Flame
    [45219]={procs={63250},icd=50}, -- Jouster's Fury
    [45263]={use=64800,buffs={64800}}, -- Wrathstone
    [45286]={procs={65014},icd=50}, -- Pyrite Infuser
    [45308]={procs={65006}}, -- Eye of the Broodmother
    [45466]={use=64707,buffs={64707}}, -- Scale of Fates
    [45490]={procs={64741},icd=45}, -- Pandora's Plea
    [45518]={procs={64713},icd=45}, -- Flare of the Heavens
    [45522]={procs={64790},icd=50}, -- Blood of the Old God
    [45609]={procs={64772},icd=45}, -- Comet's Trail
    [45866]={procs={65004},icd=45}, -- Elemental Focus Stone
    [45931]={procs={65019},icd=45}, -- Mjolnir Runestone
    [46038]={procs={65024},icd=45}, -- Dark Matter
    [46086]={use=64524,buffs={64524}}, -- Platinum Disks of Battle
    [46087]={use=64525,buffs={64525}}, -- Platinum Disks of Sorcery
    [46088]={use=64527,buffs={64527}}, -- Platinum Disks of Swiftness
    [46312]={use=64981}, -- Vanquished Clutches of Yogg-Saron
    [47115]={procs={67703,67708},icd=45}, -- Death's Verdict/Choice
    [47131]={procs={67772,67773},icd=45}, -- Heroic Death's Verdict/Choice
    [47213]={procs={67669},icd=45}, -- Abyssal Rune
    [47214]={procs={67671},icd=50}, -- Banner of Victory
    [47303]={procs={67703,67708},icd=45}, -- Death's Verdict/Choice
    [47464]={procs={67772,67773},icd=45}, -- Heroic Death's Verdict/Choice
    [47726]={use=67736,buffs={67736,67735}}, -- Talisman of Volatile Power
    [47734]={use=67695,buffs={67695}}, -- Mark of Supremacy
    [47946]={use=67744,buffs={67744,67743}}, -- Heroic Talisman of Volatile Power
    [48722]={use=67683,buffs={67683}}, -- Shard of the Crystal Heart
    [48724]={use=67684,buffs={67684}}, -- Talisman of Resurgence
    [49074]={procs={60065},icd=50}, -- Coren's Chromium Coaster
    [49076]={procs={60064},icd=45}, -- Mithril Pocketwatch
    [50198]={procs={71403},icd=50}, -- Needle-Encrusted Scorpion
    [50259]={use=71563,buffs={71563,71564}}, -- Nevermelting Ice Crystal
    [50340]={procs={71570}}, -- Muradin's Spyglass
    [50342]={procs={71401},icd=45}, -- Whispering Fanged Skull
    [50343]={procs={71541},icd=45}, -- Whispering Fanged Skull
    [50345]={procs={71572}}, -- Muradin's Spyglass
    [50348]={procs={71644},icd=45}, -- Heroic Dislodged Foreign Object
    [50351]={procs={71432}}, -- Tiny Abomination in a Jar
    [50353]={procs={71601},icd=45}, -- Dislodged Foreign Object
    [50355]={procs={71396}}, -- Herkuml War Token
    [50357]={use=71579,buffs={71579}}, -- Maghia's Misguided Quill
    [50360]={procs={71605},icd=100}, -- Phylactery of the Nameless Lich
    [50362]={procs={71484,71485,71486,71487,71491,71492},icd=105}, -- Deathbringer's Will
    [50363]={procs={71556,71557,71558,71559,71560,71561},icd=105}, -- Heroic Deathbringer's Will
    [50365]={procs={71636},icd=100}, -- Phylactery of the Nameless Lich
    [50706]={procs={71432}}, -- Heroic Tiny Abomination in a Jar
    [54569]={procs={75458},icd=45}, -- Sharpened Twilight Scale
    [54572]={procs={75466},icd=50}, -- Charred Twilight Scale
    [54588]={procs={75473},icd=50}, -- Charred Twilight Scale
    [54590]={procs={75456},icd=45}, -- Sharpened Twilight Scale
}
