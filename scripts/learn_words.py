"""The German words the learning games use, shared by the scripts that
fetch their pictures and record their speech. Keep in step with
app/lib/features/learn/domain/words.dart.

Each letter: its sound as it is written for the voice to hold ("Mmmmm";
the voice is told to say a quoted sound, not the letter's name; a vowel
is written as one drawn-out cry, "Iiih", since "Iiiii" was sometimes said
as two sounds), then
its words as (id, spoken word, OpenMoji picture). The first word is the
letter's own ("M wie Mond").
"""

LETTERS = {
    "M": ("Mmmmm", [("mond", "Mond", "1F319"), ("maus", "Maus", "1F42D"), ("milch", "Milch", "1F95B"), ("mund", "Mund", "1F444"), ("messer", "Messer", "1F52A"), ("muschel", "Muschel", "1F41A"), ("motorrad", "Motorrad", "1F3CD"), ("magnet", "Magnet", "1F9F2"), ("mikrofon", "Mikrofon", "1F3A4")]),
    "A": ("Aaah", [("apfel", "Apfel", "1F34E"), ("affe", "Affe", "1F412"), ("ampel", "Ampel", "1F6A6"), ("ananas", "Ananas", "1F34D"), ("ameise", "Ameise", "1F41C"), ("anker", "Anker", "2693"), ("avocado", "Avocado", "1F951"), ("axt", "Axt", "1FA93")]),
    "L": ("Lllll", [("lampe", "Lampe", "1F4A1"), ("loewe", "Löwe", "1F981"), ("loeffel", "Löffel", "1F944"), ("leiter", "Leiter", "1FA9C"), ("lama", "Lama", "1F999"), ("lupe", "Lupe", "1F50D"), ("lolli", "Lolli", "1F36D"), ("leopard", "Leopard", "1F406")]),
    "O": ("Oooh", [("oma", "Oma", "1F475"), ("ohr", "Ohr", "1F442"), ("orange", "Orange", "1F34A"), ("opa", "Opa", "1F474"), ("oktopus", "Oktopus", "1F419"), ("otter", "Otter", "1F9A6")]),
    "S": ("Sssss", [("sonne", "Sonne", "2600"), ("sofa", "Sofa", "1F6CB"), ("socke", "Socke", "1F9E6"), ("salat", "Salat", "1F957"), ("saege", "Säge", "1FA9A"), ("saxofon", "Saxofon", "1F3B7"), ("seife", "Seife", "1F9FC")]),
    "I": ("Iiih", [("igel", "Igel", "1F994"), ("insel", "Insel", "1F3DD")]),
    "T": ("T", [("tiger", "Tiger", "1F42F"), ("tomate", "Tomate", "1F345"), ("tasse", "Tasse", "2615"), ("tuer", "Tür", "1F6AA"), ("tasche", "Tasche", "1F45C"), ("telefon", "Telefon", "260E"), ("teddy", "Teddy", "1F9F8"), ("tanne", "Tanne", "1F332"), ("trommel", "Trommel", "1F941"), ("traktor", "Traktor", "1F69C"), ("taxi", "Taxi", "1F695"), ("torte", "Torte", "1F382")]),
    "E": ("Eeeh", [("elefant", "Elefant", "1F418"), ("ente", "Ente", "1F986"), ("erdbeere", "Erdbeere", "1F353"), ("engel", "Engel", "1F47C"), ("erde", "Erde", "1F30D")]),
    "N": ("Nnnnn", [("nase", "Nase", "1F443"), ("nuss", "Nuss", "1F330"), ("nashorn", "Nashorn", "1F98F"), ("nest", "Nest", "1FABA"), ("nadel", "Nadel", "1FAA1"), ("nudeln", "Nudeln", "1F35D"), ("nilpferd", "Nilpferd", "1F99B")]),
    "R": ("Rrrrr", [("rakete", "Rakete", "1F680"), ("rose", "Rose", "1F339"), ("roboter", "Roboter", "1F916"), ("regenbogen", "Regenbogen", "1F308"), ("ring", "Ring", "1F48D"), ("rucksack", "Rucksack", "1F392"), ("raupe", "Raupe", "1F41B"), ("regenschirm", "Regenschirm", "2602"), ("rutsche", "Rutsche", "1F6DD")]),
    "U": ("Uuuh", [("uhr", "Uhr", "1F552"), ("ufo", "Ufo", "1F6F8"), ("unterhose", "Unterhose", "1FA72")]),
    "F": ("Fffff", [("fisch", "Fisch", "1F41F"), ("feuer", "Feuer", "1F525"), ("fuss", "Fuß", "1F9B6"), ("fahrrad", "Fahrrad", "1F6B2"), ("frosch", "Frosch", "1F438"), ("fuchs", "Fuchs", "1F98A"), ("flugzeug", "Flugzeug", "2708"), ("fahne", "Fahne", "1F6A9"), ("feder", "Feder", "1FAB6"), ("fenster", "Fenster", "1FA9F")]),
    "B": ("B", [("ball", "Ball", "1F3C0"), ("banane", "Banane", "1F34C"), ("bus", "Bus", "1F68C"), ("baum", "Baum", "1F333"), ("baer", "Bär", "1F43B"), ("buch", "Buch", "1F4D6"), ("biene", "Biene", "1F41D"), ("birne", "Birne", "1F350"), ("brot", "Brot", "1F35E"), ("brille", "Brille", "1F453"), ("besen", "Besen", "1F9F9"), ("bett", "Bett", "1F6CF"), ("brezel", "Brezel", "1F968"), ("blume", "Blume", "1F33C")]),
    "H": ("Hhh", [("haus", "Haus", "1F3E0"), ("hund", "Hund", "1F415"), ("hase", "Hase", "1F407"), ("hut", "Hut", "1F3A9"), ("hand", "Hand", "270B"), ("herz", "Herz", "2764"), ("hammer", "Hammer", "1F528"), ("hose", "Hose", "1F456"), ("huhn", "Huhn", "1F414"), ("hai", "Hai", "1F988"), ("hemd", "Hemd", "1F454"), ("honig", "Honig", "1F36F"), ("hubschrauber", "Hubschrauber", "1F681")]),
    "K": ("K", [("katze", "Katze", "1F408"), ("kuh", "Kuh", "1F404"), ("kaese", "Käse", "1F9C0"), ("kuchen", "Kuchen", "1F370"), ("krone", "Krone", "1F451"), ("kerze", "Kerze", "1F56F"), ("kamel", "Kamel", "1F42B"), ("koala", "Koala", "1F428"), ("kaktus", "Kaktus", "1F335"), ("kirsche", "Kirsche", "1F352"), ("koffer", "Koffer", "1F9F3"), ("kamera", "Kamera", "1F4F7"), ("krokodil", "Krokodil", "1F40A"), ("kiwi", "Kiwi", "1F95D"), ("keks", "Keks", "1F36A")]),
    "W": ("Wwwww", [("wolke", "Wolke", "2601"), ("wal", "Wal", "1F40B"), ("wuerfel", "Würfel", "1F3B2"), ("wurm", "Wurm", "1FAB1"), ("wolf", "Wolf", "1F43A"), ("waffel", "Waffel", "1F9C7"), ("welle", "Welle", "1F30A"), ("waage", "Waage", "2696")]),
    "D": ("D", [("dino", "Dino", "1F995"), ("dose", "Dose", "1F96B"), ("delfin", "Delfin", "1F42C"), ("drache", "Drache", "1F409"), ("dusche", "Dusche", "1F6BF"), ("diamant", "Diamant", "1F48E"), ("donut", "Donut", "1F369"), ("daumen", "Daumen", "1F44D")]),
    "P": ("P", [("pinguin", "Pinguin", "1F427"), ("pizza", "Pizza", "1F355"), ("pilz", "Pilz", "1F344"), ("papagei", "Papagei", "1F99C"), ("panda", "Panda", "1F43C"), ("paprika", "Paprika", "1FAD1"), ("palme", "Palme", "1F334"), ("pinsel", "Pinsel", "1F58C"), ("paket", "Paket", "1F4E6"), ("popcorn", "Popcorn", "1F37F"), ("puzzle", "Puzzle", "1F9E9")]),
    "G": ("G", [("gabel", "Gabel", "1F374"), ("giraffe", "Giraffe", "1F992"), ("gitarre", "Gitarre", "1F3B8"), ("geist", "Geist", "1F47B"), ("gurke", "Gurke", "1F952"), ("geschenk", "Geschenk", "1F381"), ("glocke", "Glocke", "1F514"), ("gorilla", "Gorilla", "1F98D")]),
    "Z": ("Tsss", [("zug", "Zug", "1F686"), ("zebra", "Zebra", "1F993"), ("zitrone", "Zitrone", "1F34B"), ("zahn", "Zahn", "1F9B7"), ("zelt", "Zelt", "26FA"), ("zauberer", "Zauberer", "1F9D9"), ("zwiebel", "Zwiebel", "1F9C5"), ("zirkus", "Zirkus", "1F3AA")]),
}

NUMBERS = ["", "Eins", "Zwei", "Drei", "Vier", "Fünf", "Sechs", "Sieben",
           "Acht", "Neun", "Zehn", "Elf", "Zwölf"]
