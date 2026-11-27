#!/usr/bin/env python3
"""The words the learning games use, for each language they speak, shared
by the scripts that fetch their pictures and record their speech.

    python3 scripts/learn_words.py

writes app/lib/features/learn/domain/words.dart from this file; run it
after any change here.

Each language is authored on its own, not translated: its letters in the
order they are taught, and for each letter

- its sound as it is written for the voice to hold ("Mmmmm"; the voice is
  told to say a quoted sound, not the letter's name). A vowel is written
  as one drawn-out cry ("Iiih"), since "Iiiii" was sometimes said as two
  sounds. A hiss is short ("Sss"), where five were held too long; in
  English so is every held sound, in German the N ("Nnnnn" came out as
  an m). The German W is written "Vvvv": "Wwwww" was said as "w, w, w".
- its words, as "picture:Word, ...". Only words that start with the
  letter's plain sound: no "Giraffe" for an English G, no "kyckling" for a
  Swedish K, no "ship" for S. The first word is the letter's own ("M wie
  Mond").

A picture (PICTURES: its name → OpenMoji code; "": drawn for the games) has at most one word in a
language, since the clips that name it are called after the picture.
"""
import pathlib
import subprocess

PICTURES = {
    "moon": "1F319", "mouse": "1F42D", "milk": "1F95B", "mouth": "1F444",
    "knife": "1F52A", "shell": "1F41A", "motorcycle": "1F3CD",
    "magnet": "1F9F2", "microphone": "1F3A4", "apple": "1F34E",
    "monkey": "1F412", "trafficlight": "1F6A6", "pineapple": "1F34D",
    "ant": "1F41C", "anchor": "2693", "avocado": "1F951", "axe": "1FA93",
    "lightbulb": "1F4A1", "lion": "1F981", "spoon": "1F944",
    "ladder": "1FA9C", "llama": "1F999", "magnifier": "1F50D",
    "lollipop": "1F36D", "leopard": "1F406", "grandma": "1F475",
    "ear": "1F442", "orange": "1F34A", "grandpa": "1F474",
    "octopus": "1F419", "otter": "1F9A6", "sun": "2600", "sofa": "1F6CB",
    "sock": "1F9E6", "salad": "1F957", "saw": "1FA9A", "saxophone": "1F3B7",
    "soap": "1F9FC", "hedgehog": "1F994", "island": "1F3DD",
    "tiger": "1F42F", "tomato": "1F345", "cup": "2615", "door": "1F6AA",
    "handbag": "1F45C", "telephone": "260E", "teddy": "1F9F8",
    "fir": "1F332", "drum": "1F941", "tractor": "1F69C", "taxi": "1F695",
    "cake": "1F382", "elephant": "1F418", "duck": "1F986",
    "strawberry": "1F353", "angel": "1F47C", "earth": "1F30D",
    "nose": "1F443", "nut": "1F330", "rhino": "1F98F", "nest": "1FABA",
    "needle": "1FAA1", "pasta": "1F35D", "hippo": "1F99B",
    "rocket": "1F680", "rose": "1F339", "robot": "1F916",
    "rainbow": "1F308", "ring": "1F48D", "backpack": "1F392",
    "caterpillar": "1F41B", "umbrella": "2602", "slide": "1F6DD",
    "clock": "1F552", "ufo": "1F6F8", "briefs": "1FA72", "fish": "1F41F",
    "fire": "1F525", "foot": "1F9B6", "bicycle": "1F6B2", "frog": "1F438",
    "fox": "1F98A", "airplane": "2708", "flag": "1F6A9", "feather": "1FAB6",
    "window": "1FA9F", "ball": "1F3C0", "banana": "1F34C", "bus": "1F68C",
    "tree": "1F333", "bear": "1F43B", "book": "1F4D6", "bee": "1F41D",
    "pear": "1F350", "bread": "1F35E", "glasses": "1F453", "broom": "1F9F9",
    "bed": "1F6CF", "pretzel": "1F968", "flower": "1F33C", "house": "1F3E0",
    "dog": "1F415", "rabbit": "1F407", "hat": "1F3A9", "hand": "270B",
    "heart": "2764", "hammer": "1F528", "jeans": "1F456", "hen": "1F414",
    "shark": "1F988", "shirt": "1F454", "honey": "1F36F",
    "helicopter": "1F681", "cat": "1F408", "cow": "1F404", "cheese": "1F9C0",
    "cakeslice": "1F370", "crown": "1F451", "candle": "1F56F",
    "camel": "1F42B", "koala": "1F428", "cactus": "1F335", "cherry": "1F352",
    "suitcase": "1F9F3", "camera": "1F4F7", "crocodile": "1F40A",
    "kiwi": "1F95D", "cookie": "1F36A", "cloud": "2601", "whale": "1F40B",
    "die": "1F3B2", "worm": "1FAB1", "wolf": "1F43A", "waffle": "1F9C7",
    "wave": "1F30A", "scale": "2696", "dino": "1F995", "can": "1F96B",
    "dolphin": "1F42C", "dragon": "1F409", "shower": "1F6BF",
    "diamond": "1F48E", "donut": "1F369", "thumb": "1F44D",
    "penguin": "1F427", "pizza": "1F355", "mushroom": "1F344",
    "parrot": "1F99C", "panda": "1F43C", "pepper": "1FAD1", "palm": "1F334",
    "paintbrush": "1F58C", "package": "1F4E6", "popcorn": "1F37F",
    "puzzle": "1F9E9", "fork": "1F374", "giraffe": "1F992",
    "guitar": "1F3B8", "ghost": "1F47B", "cucumber": "1F952",
    "gift": "1F381", "bell": "1F514", "gorilla": "1F98D", "train": "1F686",
    "zebra": "1F993", "lemon": "1F34B", "tooth": "1F9B7", "tent": "26FA",
    "wizard": "1F9D9", "onion": "1F9C5", "circus": "1F3AA",
    # Not in a German word.
    "ambulance": "1F691", "sandwich": "1F96A", "snail": "1F40C",
    "snake": "1F40D", "turtle": "1F422", "beetle": "1FAB2",
    "ninja": "1F977", "notebook": "1F4D3",
    "olive": "1FAD2", "ox": "1F402", "car": "1F697", "carrot": "1F955",
    "goat": "1F410", "grapes": "1F347", "egg": "1F95A", "envelope": "2709",
    "elf": "1F9DD", "horse": "1F40E", "raccoon": "1F99D", "up": "2B06",
    "butterfly": "1F98B", "leaf": "1F343", "kite": "1FA81", "key": "1F511",
    "kangaroo": "1F998", "jellyfish": "1FABC", "juice": "1F9C3",
    "jar": "1FAD9", "jacket": "1F9E5", "watch": "231A",
    "watermelon": "1F349", "violin": "1F3BB", "volcano": "1F30B",
    "van": "1F690", "vase": "1F3FA", "vest": "1F9BA", "yoyo": "1FA80",
    "yarn": "1F9F6", "yawn": "1F971", "zero": "0030-FE0F-20E3",
    "ice": "1F9CA", "squirrel": "1F43F", "owl": "1F989", "pig": "1F416",
    "santa": "1F385", "donkey": "1FACF", "storm": "1F329", "moose": "1FACE",
    "eye": "1F441", "eagle": "1F985",
    # Not an emoji: drawn by scripts/draw_learn_igloo.py.
    "igloo": "",
}

# Each language's flag on the Learn screen (OpenMoji code), fetched to
# app/assets/learn/flags/<language>.png. English is American.
FLAGS = {"en": "1F1FA-1F1F8", "sv": "1F1F8-1F1EA", "de": "1F1E9-1F1EA"}

# Things that are easy to count; shown, never named.
COUNTABLES = ["apple", "ball", "fish", "banana", "duck", "rose"]

DE = {
    "M": ("Mmmmm", "moon:Mond, mouse:Maus, milk:Milch, mouth:Mund, knife:Messer, shell:Muschel, motorcycle:Motorrad, magnet:Magnet, microphone:Mikrofon"),
    "A": ("Aaah", "apple:Apfel, monkey:Affe, trafficlight:Ampel, pineapple:Ananas, ant:Ameise, anchor:Anker, avocado:Avocado, axe:Axt"),
    "L": ("Lllll", "lightbulb:Lampe, lion:Löwe, spoon:Löffel, ladder:Leiter, llama:Lama, magnifier:Lupe, lollipop:Lolli, leopard:Leopard"),
    "O": ("Oooh", "grandma:Oma, ear:Ohr, orange:Orange, grandpa:Opa, octopus:Oktopus, otter:Otter"),
    "S": ("Sss", "sun:Sonne, sofa:Sofa, sock:Socke, salad:Salat, saw:Säge, saxophone:Saxofon, soap:Seife"),
    "I": ("Iiih", "hedgehog:Igel, island:Insel"),
    "T": ("T", "tiger:Tiger, tomato:Tomate, cup:Tasse, door:Tür, handbag:Tasche, telephone:Telefon, teddy:Teddy, fir:Tanne, drum:Trommel, tractor:Traktor, taxi:Taxi, cake:Torte"),
    "E": ("Eeeh", "elephant:Elefant, duck:Ente, strawberry:Erdbeere, angel:Engel, earth:Erde"),
    "N": ("Nnn", "nose:Nase, nut:Nuss, rhino:Nashorn, nest:Nest, needle:Nadel, pasta:Nudeln, hippo:Nilpferd"),
    "R": ("Rrrrr", "rocket:Rakete, rose:Rose, robot:Roboter, rainbow:Regenbogen, ring:Ring, backpack:Rucksack, caterpillar:Raupe, umbrella:Regenschirm, slide:Rutsche"),
    "U": ("Uuuh", "clock:Uhr, ufo:Ufo, briefs:Unterhose"),
    "F": ("Fffff", "fish:Fisch, fire:Feuer, foot:Fuß, bicycle:Fahrrad, frog:Frosch, fox:Fuchs, airplane:Flugzeug, flag:Fahne, feather:Feder, window:Fenster"),
    "B": ("B", "ball:Ball, banana:Banane, bus:Bus, tree:Baum, bear:Bär, book:Buch, bee:Biene, pear:Birne, bread:Brot, glasses:Brille, broom:Besen, bed:Bett, pretzel:Brezel, flower:Blume"),
    "H": ("Hhh", "house:Haus, dog:Hund, rabbit:Hase, hat:Hut, hand:Hand, heart:Herz, hammer:Hammer, jeans:Hose, hen:Huhn, shark:Hai, shirt:Hemd, honey:Honig, helicopter:Hubschrauber"),
    "K": ("K", "cat:Katze, cow:Kuh, cheese:Käse, cakeslice:Kuchen, crown:Krone, candle:Kerze, camel:Kamel, koala:Koala, cactus:Kaktus, cherry:Kirsche, suitcase:Koffer, camera:Kamera, crocodile:Krokodil, kiwi:Kiwi, cookie:Keks"),
    "W": ("Vvvv", "cloud:Wolke, whale:Wal, die:Würfel, worm:Wurm, wolf:Wolf, waffle:Waffel, wave:Welle, scale:Waage"),
    "D": ("D", "dino:Dino, can:Dose, dolphin:Delfin, dragon:Drache, shower:Dusche, diamond:Diamant, donut:Donut, thumb:Daumen"),
    "P": ("P", "penguin:Pinguin, pizza:Pizza, mushroom:Pilz, parrot:Papagei, panda:Panda, pepper:Paprika, palm:Palme, paintbrush:Pinsel, package:Paket, popcorn:Popcorn, puzzle:Puzzle"),
    "G": ("G", "fork:Gabel, giraffe:Giraffe, guitar:Gitarre, ghost:Geist, cucumber:Gurke, gift:Geschenk, bell:Glocke, gorilla:Gorilla"),
    "Z": ("Tsss", "train:Zug, zebra:Zebra, lemon:Zitrone, tooth:Zahn, tent:Zelt, wizard:Zauberer, onion:Zwiebel, circus:Zirkus"),
}

# Swedish. K and G only before a, o, u, å or a consonant (hard); O only
# as in "orm"; no sj-, stj-, skj-, lj-, hj-, dj-. Without C, Q, W, X, Z
# (loan letters) and Y (too few words with a picture).
SV = {
    "M": ("Mmmmm", "moon:Måne, mouse:Mus, milk:Mjölk, mouth:Mun, motorcycle:Motorcykel, magnet:Magnet, microphone:Mikrofon, ant:Myra, carrot:Morot"),
    "A": ("Aaah", "monkey:Apa, pineapple:Ananas, anchor:Ankare, duck:Anka, orange:Apelsin, avocado:Avokado, ambulance:Ambulans"),
    "L": ("Lllll", "lightbulb:Lampa, lion:Lejon, llama:Lama, leopard:Leopard, leaf:Löv, onion:Lök"),
    "O": ("Oooh", "snake:Orm, cheese:Ost, olive:Oliv"),
    "S": ("Sss", "sun:Sol, sofa:Soffa, sock:Socka, salad:Sallad, saw:Såg, saxophone:Saxofon, snail:Snigel, ghost:Spöke, mushroom:Svamp"),
    "I": ("Iiih", "hedgehog:Igelkott, beetle:Insekt, ice:Is"),
    "T": ("T", "tiger:Tiger, tomato:Tomat, telephone:Telefon, train:Tåg, tent:Tält, tooth:Tand, cake:Tårta, drum:Trumma, tractor:Traktor, taxi:Taxi"),
    "E": ("Eeeh", "elephant:Elefant, squirrel:Ekorre, fire:Eld"),
    "N": ("Nnn", "nose:Näsa, nut:Nöt, rhino:Noshörning, needle:Nål, teddy:Nalle, key:Nyckel"),
    "R": ("R", "rocket:Raket, rose:Ros, robot:Robot, rainbow:Regnbåge, ring:Ring, backpack:Ryggsäck, fox:Räv"),
    "U": ("U", "owl:Uggla, ufo:Ufo, clock:Ur"),
    "F": ("Fffff", "fish:Fisk, foot:Fot, airplane:Flygplan, flag:Flagga, feather:Fjäder, window:Fönster, butterfly:Fjäril"),
    "B": ("B", "ball:Boll, banana:Banan, bus:Buss, bear:Björn, book:Bok, bee:Bi, bread:Bröd, flower:Blomma, car:Bil"),
    "H": ("Hhh", "house:Hus, dog:Hund, hat:Hatt, hand:Hand, hammer:Hammare, honey:Honung, helicopter:Helikopter, shark:Haj, horse:Häst, hen:Höna"),
    "K": ("K", "cat:Katt, cow:Ko, crown:Krona, camel:Kamel, koala:Koala, cactus:Kaktus, camera:Kamera, crocodile:Krokodil, cookie:Kaka, rabbit:Kanin, cup:Kopp, bell:Klocka"),
    "V": ("Vvvvv", "whale:Val, wolf:Varg, waffle:Våffla, wave:Våg, volcano:Vulkan, vase:Vas, handbag:Väska, watermelon:Vattenmelon"),
    "D": ("D", "dino:Dinosaurie, dolphin:Delfin, dragon:Drake, diamond:Diamant, shower:Dusch, door:Dörr"),
    "P": ("P", "penguin:Pingvin, pizza:Pizza, parrot:Papegoja, panda:Panda, pepper:Paprika, palm:Palm, paintbrush:Pensel, package:Paket, popcorn:Popcorn, puzzle:Pussel, pear:Päron, umbrella:Paraply"),
    "G": ("G", "fork:Gaffel, gorilla:Gorilla, cucumber:Gurka, glasses:Glasögon, pig:Gris, frog:Groda"),
    "J": ("Jjj", "strawberry:Jordgubbe, jacket:Jacka, earth:Jorden, santa:Jultomte"),
    "Å": ("Åååh", "donkey:Åsna, storm:Åska"),
    "Ä": ("Ä", "apple:Äpple, egg:Ägg, moose:Älg, angel:Ängel"),
    "Ö": ("Ööh", "ear:Öra, eye:Öga, island:Ö, eagle:Örn"),
}

# American English. Short vowels only (apple, egg, insect, octopus,
# umbrella), hard C and G only, no digraphs (ship, chair, thumb, whale),
# no silent letters (knee), no tr-/dr- (they sound like "chr", "jr").
# Without Q and X.
EN = {
    "M": ("Mmm", "moon:Moon, mouse:Mouse, milk:Milk, mouth:Mouth, motorcycle:Motorcycle, magnet:Magnet, microphone:Microphone, monkey:Monkey, mushroom:Mushroom"),
    "A": ("Aaah", "apple:Apple, ant:Ant, anchor:Anchor, axe:Axe, crocodile:Alligator, ambulance:Ambulance"),
    "S": ("Sss", "sun:Sun, sofa:Sofa, sock:Sock, salad:Salad, saw:Saw, saxophone:Saxophone, soap:Soap, sandwich:Sandwich, snail:Snail, snake:Snake"),
    "T": ("T", "tiger:Tiger, tomato:Tomato, telephone:Telephone, teddy:Teddy bear, taxi:Taxi, tent:Tent, tooth:Tooth, turtle:Turtle"),
    "I": ("I", "beetle:Insect, igloo:Igloo"),
    "N": ("Nnn", "nose:Nose, nut:Nut, nest:Nest, needle:Needle, pasta:Noodles, ninja:Ninja, notebook:Notebook"),
    "P": ("P", "penguin:Penguin, pizza:Pizza, parrot:Parrot, panda:Panda, pepper:Pepper, paintbrush:Paintbrush, popcorn:Popcorn, puzzle:Puzzle, pear:Pear, pineapple:Pineapple, pig:Pig"),
    "O": ("O", "octopus:Octopus, otter:Otter, olive:Olive, ox:Ox"),
    "D": ("D", "dog:Dog, duck:Duck, door:Door, dino:Dinosaur, dolphin:Dolphin, diamond:Diamond, donut:Donut, die:Dice"),
    "C": ("K", "cat:Cat, cow:Cow, cake:Cake, candle:Candle, camel:Camel, cactus:Cactus, camera:Camera, cookie:Cookie, cup:Cup, can:Can, cucumber:Cucumber, caterpillar:Caterpillar, car:Car, carrot:Carrot"),
    "G": ("G", "goat:Goat, gorilla:Gorilla, guitar:Guitar, ghost:Ghost, gift:Gift, glasses:Glasses, grapes:Grapes, grandma:Grandma, grandpa:Grandpa"),
    "E": ("E", "egg:Egg, elephant:Elephant, envelope:Envelope, elf:Elf"),
    "H": ("Hhh", "house:House, hat:Hat, hand:Hand, heart:Heart, hammer:Hammer, honey:Honey, helicopter:Helicopter, hippo:Hippo, hedgehog:Hedgehog, horse:Horse, hen:Hen"),
    "R": ("Rrr", "rocket:Rocket, rose:Rose, robot:Robot, rainbow:Rainbow, ring:Ring, rabbit:Rabbit, raccoon:Raccoon"),
    "U": ("U", "umbrella:Umbrella, briefs:Underwear, up:Up"),
    "B": ("B", "ball:Ball, banana:Banana, bus:Bus, bear:Bear, book:Book, bee:Bee, bed:Bed, bell:Bell, backpack:Backpack, bicycle:Bike, bread:Bread, broom:Broom, butterfly:Butterfly"),
    "F": ("F", "fish:Fish, fire:Fire, foot:Foot, fox:Fox, fork:Fork, feather:Feather, frog:Frog, flag:Flag, flower:Flower"),
    "L": ("Lll", "lion:Lion, ladder:Ladder, lemon:Lemon, lollipop:Lollipop, leopard:Leopard, llama:Llama, lightbulb:Light bulb, leaf:Leaf"),
    "K": ("K", "kite:Kite, key:Key, kiwi:Kiwi, koala:Koala, kangaroo:Kangaroo"),
    "J": ("J", "jellyfish:Jellyfish, jeans:Jeans, juice:Juice, jar:Jar, jacket:Jacket"),
    "W": ("Wuh", "worm:Worm, wolf:Wolf, waffle:Waffle, wave:Wave, window:Window, wizard:Wizard, watch:Watch, watermelon:Watermelon"),
    "V": ("Vvv", "violin:Violin, volcano:Volcano, van:Van, vase:Vase, vest:Vest"),
    "Y": ("Yuh", "yoyo:Yo-yo, yarn:Yarn, yawn:Yawn"),
    "Z": ("Zzz", "zebra:Zebra, zero:Zero"),
}


def _parse(letters):
    return {
        letter: (sound, [tuple(w.split(":")) for w in words.split(", ")])
        for letter, (sound, words) in letters.items()
    }


# Language → letter → (sound, [(picture, spoken word)]), letters in the
# order they are taught: common ones first that can be held ("mmm") and
# look unlike each other.
LETTERS = {"de": _parse(DE), "sv": _parse(SV), "en": _parse(EN)}

# What the voice is told besides, for the clips with a letter's sound,
# where the way it is written wasn't enough (found by ear, and for German
# by trying each way some 8 times with gpt-audio-1.5 listening): the Swedish K
# was said as its name, N like an m, a written-out R, U and Ä badly or far
# too long.
_AS_IN_WORD = "Ljudet ska låta precis som i början av ordet som följer."
HINTS = {
    # The German H came out with a vowel ("Ha", "Hö"), the S as its name.
    "de": {
        "H": "Der Laut in Anführungszeichen ist nur ein leiser Hauch, wie "
             "wenn man an eine kalte Fensterscheibe haucht. Ohne Stimme, ohne "
             "Vokal danach, nicht den Buchstabennamen Ha.",
        "S": "Der Laut in Anführungszeichen ist der Laut, mit dem das Wort "
             "Sonne anfängt: ein gesummtes s wie eine Biene. Sprich ihn genau "
             "einmal, ohne Pause darin. Sag nie den Buchstabennamen Es.",
    },
    "sv": {
        "R": _AS_IN_WORD,
        "Ä": _AS_IN_WORD,
        "U": _AS_IN_WORD,
        "N": "N-ljudet sägs med tungspetsen bakom tänderna och öppen mun, "
             "som i början av ordet näsa. Det är inte ett m.",
        "K": "Säg aldrig bokstavens namn kå. Säg bara det korta, hårda "
             "k-ljudet som ordet katt börjar med.",
    },
    # A held short vowel sounded strange; said once and short it is right.
    "en": {
        "E": "The sound is the short e of egg, bed and red, said once and "
             "short. Never the letter's name.",
        "I": "The sound is the short i of insect, it and sit, said once and "
             "short. Never the letter's name 'eye'.",
        "O": "The sound is the short o of octopus, hot and pot, said once "
             "and short. Never the letter's name 'oh'.",
        "U": "The sound is the short u of umbrella, up and cup, said once "
             "and short. Never the letter's name 'you'.",
        "G": "The sound is the hard g that goat starts with, short, said "
             "once. Never the letter's name 'jee'.",
        "F": "The sound is the f that fish starts with, a short hiss, said "
             "once. Never the letter's name 'eff'.",
    },
}

# Letters that make the same sound: never offered side by side.
ALIKE = {"de": [], "sv": [], "en": [["C", "K"]]}

# The games' names, in the Learn screen's order (LearnGame in games.dart):
# shown under their cards and said.
GAMES = ["count", "track", "next", "more", "clock", "set", "letters", "first"]
NAMES = {
    "de": ["Wie viele?", "Zahlenweg", "Was kommt danach?", "Wo sind mehr?",
           "Welche Uhr?", "Uhr stellen", "Buchstaben", "Womit fängt es an?"],
    "sv": ["Hur många?", "Sifferstigen", "Vad kommer sen?", "Var finns flest?",
           "Vilken klocka?", "Ställ klockan", "Bokstäver", "Vad börjar det på?"],
    "en": ["How many?", "Number path", "What comes next?", "Which has more?",
           "Which clock?", "Set the clock", "Letters", "What starts with it?"],
}


def check():
    for lang, letters in LETTERS.items():
        seen = {}
        for letter, (_, words) in letters.items():
            for picture, said in words:
                assert picture in PICTURES, f"{lang} {said}: no picture {picture}"
                assert picture not in seen, f"{lang}: {picture} is {seen[picture]} and {said}"
                assert said[0].upper() == letter, f"{lang} {letter}: {said}"
                seen[picture] = said
    assert all(c in PICTURES for c in COUNTABLES)


def dart() -> str:
    q = lambda s: "'" + s.replace("'", "\\'") + "'"  # noqa: E731
    out = [
        "// Written by scripts/learn_words.py from its word lists: change them",
        "// there and run it again.",
        "",
        "/// What the learning games teach in one language: authored on its own,",
        "/// not translated.",
        "class LearnWords {",
        "  const LearnWords({",
        "    required this.letterOrder,",
        "    required this.wordsByLetter,",
        "    required this.alike,",
        "    required this.gameNames,",
        "  });",
        "",
        "  /// The letters the games teach, in the order they are introduced:",
        "  /// common ones first that can be held (\"mmm\") and look unlike each",
        "  /// other.",
        "  final List<String> letterOrder;",
        "",
        "  /// Words that start with each letter's plain sound, by their pictures",
        "  /// (`assets/learn/pictures/<picture>.png`); each has spoken clips. The",
        "  /// first is the letter's own (\"M wie Mond\").",
        "  final Map<String, List<String>> wordsByLetter;",
        "",
        "  /// Letters that make the same sound: never offered side by side.",
        "  final List<List<String>> alike;",
        "",
        "  /// The games' names, in `LearnGame`'s order.",
        "  final List<String> gameNames;",
        "}",
        "",
        "/// The languages the games speak, by `Language.code`.",
        "const learnWords = {",
    ]
    for lang, letters in LETTERS.items():
        out += [
            f"  '{lang}': LearnWords(",
            "    letterOrder: [" + ", ".join(q(l) for l in letters) + "],",
            "    wordsByLetter: {",
        ]
        for letter, (_, words) in letters.items():
            out.append(f"      {q(letter)}: [" + ", ".join(q(p) for p, _ in words) + "],")
        out += [
            "    },",
            "    alike: [" + ", ".join("[" + ", ".join(q(l) for l in group) + "]" for group in ALIKE[lang]) + "],",
            "    gameNames: [" + ", ".join(q(n) for n in NAMES[lang]) + "],",
            "  ),",
        ]
    out += [
        "};",
        "",
        "/// Things that are easy to count.",
        "const countables = [" + ", ".join(q(c) for c in COUNTABLES) + "];",
        "",
    ]
    return "\n".join(out)


check()

if __name__ == "__main__":
    target = pathlib.Path(__file__).parent.parent / "app/lib/features/learn/domain/words.dart"
    target.write_text(dart())
    subprocess.run(["dart", "format", str(target)], check=True, capture_output=True)
    print(f"wrote {target}")
