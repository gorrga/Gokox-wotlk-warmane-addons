-- Original short mechanic hints for DBM-Warmane's ICC module IDs.
-- Match the announced base spell ID, not the localized spell name.
-- Actual mitigation, stacks, custom server scripts and raid tactics vary.
GokoxDBMHints=GokoxDBMHints or {}
local H=GokoxDBMHints
local D={};H.Data=D
local function E(mod,id,name,effect,action,level,extra)
    D[mod]=D[mod] or {}
    local v=extra or {};v.name=name;v.effect=effect;v.action=action;v.level=level or "warn"
    D[mod][id]=v
end
-- Lower Spire
local m="LordMarrowgar"
E(m,69076,"Bone Storm","Whirling damage is worse close to boss","SPREAD / KEEP DISTANCE","danger",{soon="GET READY TO SPREAD"})
E(m,69057,"Bone Spike Graveyard","Impales players, prevents actions","BREAK SPIKES","danger",{dps="KILL SPIKES"})
E(m,72669,"Impaled","Trapped and taking damage","FREE IMPALED PLAYERS","danger",{healer="HEAL IMPALED PLAYERS"})
E(m,69146,"Coldflame","Burning ground damages every tick","STEP OUT","danger")

m="Deathwhisper"
E(m,70900,"Dark Transformation","Mutated fanatic hits much harder","KITE / KILL FROM RANGE","warn",{tank="KITE THE FANATIC"})
E(m,70901,"Dark Empowerment","Empowered adherent gains dangerous spells","FOCUS ADD","warn")
E(m,70674,"Vampiric Might","Add heals itself from attacks","DISPEL / SPELLSTEAL","danger")
E(m,71236,"Dark Martyrdom","Dying add explodes","MOVE AWAY","danger")
E(m,71289,"Dominate Mind","Target becomes hostile to the raid","CC TARGET, DON'T KILL","danger",{self="RAID WILL CC YOU"})
E(m,71001,"Death and Decay","Damaging ground area","STEP OUT","danger")
E(m,71426,"Vengeful Shade","Ghost explodes on contact","AVOID GHOSTS","danger",{self="KITE AWAY",near="MOVE AWAY FROM GHOST"})
E(m,71204,"Touch of Insignificance","Stacks reduce threat generation","TANKS SWAP AS ASSIGNED","warn",{tank="SWAP BEFORE HIGH STACKS",taunt="TAUNT BOSS"})
E(m,71237,"Curse of Torpor","Increases ability cooldowns","DECURSE","danger",{self="REQUEST DECURSE"})
E(m,72007,"Frostbolt","Heavy frost hit on tank","INTERRUPT","danger")
E(m,"adds","Add wave","Adds spawn from side doors","PICK UP / KILL ADDS","warn")
E(m,"revive","Add revival","Dead cultist returns empowered","FOCUS REVIVED ADD","warn")

m="GunshipBattle"
E(m,69705,"Below Zero","Mage freezes ship cannons","BOARD AND KILL MAGE","danger")
E(m,71188,"Experienced","Enemy soldier grows stronger","KILL ADD","info")
E(m,71193,"Veteran","Enemy soldier grows stronger","KILL ADD","warn")
E(m,71195,"Elite","Enemy soldier grows stronger","FOCUS ADD","warn")
E(m,69638,"Battle Fury","Enemy commander damage stacks","LIMIT BOARDING TIME","danger",{tank="LEAVE BEFORE HIGH STACKS"})
E(m,69652,"Bladestorm","Whirlwind hits nearby players","MOVE OUT","danger")
E(m,69651,"Wounding Strike","Reduces healing received","HEAL / DEFENSIVE","warn")
E(m,"adds","Boarding adds","Enemies board your ship","PICK UP ADDS","warn")

m="Deathbringer"
E(m,72737,"Frenzy","Boss attacks faster at low health","PREPARE TANK CDS","danger",{tank="USE DEFENSIVE",healer="FOCUS TANK"})
E(m,72378,"Blood Nova","Splash damage grants Blood Power","SPREAD RANGED","warn")
E(m,72293,"Mark of the Fallen Champion","Marked player takes repeated damage from boss hits","HEAL MARKED TARGET","danger",{self="STAY ALIVE / DEFENSIVE",healer="FOCUS MARKED PLAYER"})
E(m,72444,"Mark of the Fallen Champion","Marked player takes repeated damage from boss hits","HEAL MARKED TARGET","danger",{self="STAY ALIVE / DEFENSIVE"})
E(m,72385,"Boiling Blood","Physical damage over time grants Blood Power","HEAL TARGET","warn",{self="USE DEFENSIVE IF NEEDED"})
E(m,72410,"Rune of Blood","Boss heals on attacks against marked tank","TANK SWAP","danger",{taunt="TAUNT BOSS",tank="SWAP TANKS",self="LET OFF-TANK TAUNT"})
E(m,72173,"Blood Beasts","Hits feed boss Blood Power","SLOW / KITE / KILL","danger",{self="RUN FROM BEASTS",soon="PREPARE ADDS"})
E(m,72769,"Scent of Blood","Beasts hit much harder; movement slowed","CONTROL BEASTS / STAY AWAY","danger")
-- Plagueworks
m="Festergut"
E(m,69166,"Inhaled Blight","Boss melee damage and speed increase","PREPARE TANK CDS","warn",{tank="USE DEFENSIVES ON HIGH STACKS",healer="FOCUS TANK"})
E(m,72219,"Gastric Bloat","10 stacks causes lethal explosion","SWAP AT 9 STACKS","danger",{taunt="TAUNT BOSS",tank="SWAP AT 9 STACKS"})
E(m,69279,"Gas Spore","Explodes for inoculation: 25% shadow reduction per stack","STACK AT ASSIGNED SPORE","warn",{self="MOVE TO ASSIGNED GROUP"})
E(m,69240,"Vile Gas","Disorients and splashes nearby allies","KEEP RANGED SPREAD","danger",{self="STAY AWAY FROM OTHERS"})
E(m,69195,"Pungent Blight","Huge raid shadow burst","RAID CDS / HEAL","danger")
E(m,72297,"Malleable Goo","Impact damages and slows attacks/casts","DODGE GOO","danger")

m="Rotface"
E(m,69508,"Slime Spray","Frontal damaging cone","MOVE BEHIND BOSS","danger")
E(m,69674,"Mutated Infection","DoT spawns Little Ooze when removed","TARGET TO OOZE TANK","danger",{self="RUN TO OOZE TANK",healer="DISPEL ONLY AT OOZE TANK"})
E(m,69760,"Radiating Ooze","Nearby ooze deals constant damage","STAY AWAY FROM BIG OOZE","danger",{tank="KITE BIG OOZE"})
E(m,69774,"Sticky Ooze","Slowing damaging puddle","STEP OUT","danger")
E(m,69558,"Unstable Ooze","Big Ooze explodes at 5 stacks","PREPARE TO SPREAD","warn")
E(m,69839,"Unstable Ooze Explosion","Ooze projectiles land where raid stood","MOVE AFTER PROJECTILES LAUNCH","danger")
E(m,72272,"Vile Gas","Disorienting splash damage","SPREAD RANGED","danger",{self="MOVE AWAY FROM OTHERS"})
E(m,"ooze","Little Ooze","Chases its infected player","LEAD TO BIG OOZE","warn",{self="KITE TO BIG OOZE"})

m="Putricide"
E(m,70341,"Slime Puddle","Growing damaging puddle","STAY OUT / ABOM EAT","danger")
E(m,70351,"Unstable Experiment","Ooze or gas add spawns","SWITCH TO ADD","warn",{soon="PREPARE TO SWITCH"})
E(m,70447,"Volatile Ooze Adhesive","Rooted target; impact damage shared","STACK ON ROOTED TARGET","danger",{self="STAY / RAID STACK ON YOU"})
E(m,70672,"Gaseous Bloat","Gas cloud chases; contact hurts raid","TARGET KITE, RAID KILL ADD","danger",{self="KITE GAS CLOUD"})
E(m,72833,"Gaseous Bloat","Gas cloud targeting a player","CLEAR KITE PATH","danger")
E(m,70911,"Unbound Plague","Growing DoT spreads by proximity","TARGET PASS AS ASSIGNED","danger",{self="PASS PLAGUE SAFELY"})
E(m,71255,"Choking Gas Bomb","Explodes and reduces your hit chance","MOVE AWAY FROM BOMBS","danger",{soon="GET READY TO MOVE"})
E(m,72295,"Malleable Goo","Impact slows attacks/casts","DODGE GOO","danger")
E(m,72451,"Mutated Plague","Stacking tank debuff damages entire raid","TANK ROTATION / STAY ALIVE","danger",{tank="SWAP AS ASSIGNED",healer="KEEP DEBUFFED TANKS ALIVE"})
E(m,71617,"Tear Gas","Transition stuns raid","PREPARE NEXT PHASE","info")
E(m,72843,"Volatile Experiment","Both ooze types spawn in transition","FOLLOW OOZE ASSIGNMENT","danger")
E(m,70352,"Ooze Variable","Assigned to the green ooze","ATTACK GREEN OOZE","warn")
E(m,70353,"Gas Variable","Assigned to the orange gas add","ATTACK ORANGE CLOUD","warn")
E(m,"reengage","Re-engage","Boss returns after transition","RESUME ASSIGNED TARGET","info")
-- Crimson Hall
m="BPCouncil"
E(m,72999,"Shadow Prison","Movement adds stacking shadow damage","STOP MOVING TO RESET","danger")
E(m,72053,"Kinetic Bomb","Bomb explodes if it touches floor","RANGED KEEP BOMB UP","danger")
E(m,72037,"Shock Vortex","Knockback and area damage","AVOID VORTEX","danger",{self="MOVE AWAY",near="MOVE AWAY"})
E(m,72039,"Empowered Shock Vortex","Every nearby player causes knockback","SPREAD 12 YARDS","danger")
E(m,71718,"Conjure Flame","Fire orb follows a player","TARGET KITE OUT","warn",{self="KITE OUT"})
E(m,72040,"Empowered Flame","Huge splash blast unless orb shrinks","TARGET KITE OUT / HELP SHRINK","danger",{self="KITE AWAY FROM RAID",near="CLEAR TARGET PATH"})
E(m,71807,"Glittering Sparks","Frontal DoT and snare","AVOID FRONT / DISPEL","warn")
E(m,71943,"Dark Nucleus","Reduces shadow damage to its target","KEEP NUCLEI ON KELESETH TANK","warn",{tank="COLLECT IF KELESETH TANK"})
E(m,"switch","Invocation of Blood","Only empowered prince takes damage","SWITCH TO ACTIVE PRINCE","info",{soon="PREPARE TO SWITCH"})

m="Lanathel"
E(m,71340,"Pact of the Darkfallen","Growing shadow pulses until links within 5 yd","LINKED PLAYERS STACK","danger",{self="STACK WITH LINKED PLAYERS",soon="PREPARE TO MEET IF LINKED"})
E(m,71510,"Blood Mirror","Closest ally mirrors main tank damage","KEEP OFF-TANK CLOSEST","warn",{healer="HEAL BOTH TANKS"})
E(m,71266,"Swarming Shadows","Leaves damaging shadow trails","TARGET RUN TO WALL","danger",{self="RUN TO WALL",gtfo="STEP OFF SHADOW TRAIL",soon="PREPARE TO MOVE IF TARGETED"})
E(m,73070,"Incite Terror","Raid-wide fear before air phase","SPREAD AFTER FEAR","danger",{soon="PREPARE FEAR BREAK / SPREAD"})
E(m,70946,"Vampiric Bite","Turns target into vampire","FOLLOW BITE ASSIGNMENT","info")
E(m,70877,"Frenzied Bloodthirst","Bite before timer ends or become mind-controlled","BITE ASSIGNED UNBITTEN PLAYER","danger",{self="BITE ASSIGNED PLAYER NOW",soon="PLAN NEXT BITE"})
E(m,70867,"Essence of the Blood Queen","+100% damage and healing from damage dealt","BURST DPS / PLAN BITE","info")
E(m,71772,"Bloodbolt Whirl","Air phase splash bolts hit clustered players","SPREAD 6 YARDS / HEAL","danger")
E(m,70923,"Uncontrollable Frenzy","Player missed bite and is hostile","FOLLOW RAID LEAD / CONTROL","danger")
-- Frostwing Halls
m="Valithria"
E(m,70751,"Corrosion","Stacking armor reduction","HEAL / MANAGE TANK STACKS","warn")
E(m,70633,"Gut Spray","Physical DoT and damage-taken debuff","DEFENSIVE / HEAL TARGET","warn")
E(m,71179,"Mana Void","Ground zone drains mana","STEP OUT","danger")
E(m,70588,"Suppression","Add reduces healing received by Valithria","KILL SUPPRESSERS","danger")
E(m,72483,"Nightmare Portal","Healers enter for stacking healing buff","ASSIGNED HEALERS TAKE PORTALS","warn",{healer="TAKE ASSIGNED PORTAL"})
E(m,69325,"Lay Waste","Blazing Skeleton channels raid-wide damage","KILL SKELETON NOW","danger")
E(m,70935,"Suppressers","Adds reduce dragon's healing received","KILL SUPPRESSERS","warn")

m="Sindragosa"
E(m,69766,"Instability","Each cast adds delayed arcane backlash","STOP CASTING / LET STACKS RESET","danger",{heroicEffect="Backlash splashes allies within 20 yd",heroicAction="MOVE AWAY / STOP CASTING"})
E(m,70106,"Chilled to the Bone","Melee attacks can stack frost DoT","STOP ATTACKS TO RESET","warn")
E(m,70126,"Frost Beacon","Target becomes Ice Tomb; nearby allies freeze","MARKED TO ASSIGNED SPOTS","danger",{self="MOVE TO ASSIGNED TOMB SPOT",near="STAY CLEAR OF MARKED PLAYER"})
E(m,69649,"Frost Breath","Heavy frontal frost hit and slow","AVOID FRONT / TANK CDS","danger",{tank="DEFENSIVE",healer="FOCUS TANK"})
E(m,69762,"Unchained Magic","Spell casts build Instability backlash","TARGET LIMIT CASTS","danger",{self="LIMIT CASTS / RESET STACKS",heroicSelf="MOVE OUT / LIMIT CASTS",heroicEffect="Casts stack splashing arcane backlash"})
E(m,70123,"Blistering Cold","After pull-in, lethal frost burst near boss","RUN 25 YARDS OUT","danger")
E(m,70128,"Mystic Buffet","Stacks increase magic damage taken","RESET BEHIND ICE TOMB","danger",{tank="SWAP / RESET BEHIND TOMB"})
E(m,"air","Air phase","Frost bombs and Ice Tombs","USE TOMBS FOR COVER","danger")
E(m,"land","Landing soon","Ground phase resumes","RETURN TO FLANK","info")
-- Frozen Throne
m="LichKing"
E(m,70372,"Shambling Horror","Large add needs off-tank, plague kills it","OFF-TANK PICKS UP HORROR","warn",{tank="PICK UP IF ASSIGNED",soon="PREPARE ADD"})
E(m,70358,"Drudge Ghouls","Small adds carry Necrotic Plague","GROUP ADDS AT OFF-TANK","warn")
E(m,72143,"Enrage","Horror melee damage increases","REMOVE ENRAGE / DEFENSIVE","danger",{tank="DEFENSIVE",healer="FOCUS ADD TANK"})
E(m,28747,"Frenzy","Low-health horror attack speed increases","DEFENSIVE / STUN IF ASSIGNED","danger")
E(m,70337,"Necrotic Plague","Lethal DoT jumps on dispel or death","TARGET TO ADD TANK, THEN DISPEL","danger",{self="RUN TO ADD TANK BEFORE DISPEL",healer="DISPEL WHEN TARGET REACHES ADDS",soon="PREPARE TO HANDLE PLAGUE"})
E(m,70541,"Infest","DoT grows until healed above 90% HP","HEAL ABOVE 90% HP","danger",{healer="HEAL RAID ABOVE 90%"})
E(m,73539,"Shadow Trap","Trap knocks players off platform","MOVE AWAY / WIPE RISK","danger",{self="DROP AWAY FROM RAID",near="CLEAR TRAP AREA"})
E(m,72762,"Defile","Damage makes the pool grow rapidly","SPREAD / MOVE OUT NOW","danger",{self="DROP OUTSIDE RAID / RUN OUT",near="MOVE OUT NOW / WIPE RISK",soon="SPREAD BEFORE CAST"})
E(m,69409,"Soul Reaper","Delayed heavy shadow hit + boss haste","TANK DEFENSIVE / HEAL","danger",{self="USE DEFENSIVE",healer="FOCUS TANK",tank="DEFENSIVE / ASSIGNED SWAP",taunt="TAUNT AS ASSIGNED",damage={normal10=50,normal25=60,heroic10=60,heroic25=70}})
E(m,69037,"Val'kyr Shadowguard","Carries player toward platform edge","STUN / SLOW / FOCUS VAL'KYR","danger",{heroicAction="STUN / SLOW / DPS TO 50%"})
E(m,70498,"Vile Spirits","Spirits explode on players","KILL / SOAK AS ASSIGNED","danger")
E(m,68980,"Harvest Soul","Heavy shadow channel leads to Frostmourne","HEAL TARGET / SURVIVE","danger",{self="SURVIVE CHANNEL"})
E(m,73654,"Harvest Souls","Raid pulled into Frostmourne","GROUP / AVOID SPIRIT BOMBS","danger")
E(m,73650,"Restore Soul","Raid returns from Frostmourne","GET READY FOR DEFILE","warn")
E(m,68981,"Remorseless Winter","Deadly frost storm covers center","RUN TO OUTER EDGE","danger")
E(m,72262,"Quake","Outer platform collapses","RUN TO CENTER NOW","danger")
E(m,69200,"Raging Spirit","Add spawns on marked player","TARGET TO TANK / FACE AWAY","danger",{self="MOVE TO ASSIGNED TANK"})
E(m,69103,"Ice Sphere","Chasing sphere knocks back on contact","RANGED KILL SPHERES","danger",{self="MOVE AWAY FROM SPHERE"})
E(m,68983,"Remorseless Winter","Damaging frost zone","STEP OUT","danger")
-- Trash: only DBM's registered alerts, no independent combat-log polling.
m="ICCTrash"
E(m,71022,"Disrupting Shout","Interrupts spellcasting and locks school","STOP CAST BEFORE SHOUT","danger")
E(m,69483,"Dark Reckoning","Delayed shadow hit damages nearby allies","TARGET MOVE AWAY","danger",{self="MOVE AWAY FROM RAID"})
E(m,72865,"Death Plague","Lethal infection jumps to nearby ally","PASS TO ELIGIBLE PLAYER","danger",{self="FIND ELIGIBLE PLAYER / FOLLOW RAID"})
E(m,71159,"Zombie spawn","Adds join the fight","PICK UP / KILL ADDS","warn")
E(m,71127,"Mortal Wound","Stacking healing received reduction","TANKS SWAP / HEAL","warn",{tank="SWAP AS ASSIGNED"})
E(m,71123,"Decimate","Reduces raid to very low health","HEAL RAID QUICKLY","danger",{soon="PREPARE RAID HEALS"})
E(m,70451,"Blood Mirror","Links damage to another target","HEAL LINKED PLAYERS","warn")
E(m,70432,"Blood Sap","Dangerous bleed on target","HEAL TARGET","warn")
E(m,70645,"Chains of Shadow","Shadow attack jumps nearby","SPREAD","warn")
E(m,71785,"Conflagration","Burning target damages nearby players","TARGET SPREAD OUT","danger",{self="MOVE OUT"})
E(m,71298,"Banish","Target temporarily cannot act","KEEP OTHER PLAYERS SAFE","warn")
E(m,71942,"Severed Essence","Summoned copies use player abilities","MOVE / CONTROL ADD","warn")
E(m,71088,"Blight Bomb","Explosive area damage","MOVE AWAY / DEFENSIVE","danger")
E(m,70305,"Blade Trap","Spinning blade damages on contact","STEP AWAY","danger")
E(m,"trap","Trap activated","Dangerous trash released","TANKS PICK UP ADDS","danger")
E(m,"gauntlet","Gauntlet","Waves of frostwing adds spawn","GROUP / KILL WAVES","warn")
