class_name DialogScripts
## Alle Gespräche im Dorf. Hier kann man Texte einfach ändern oder neue dazuschreiben.
##
## Pro Figur:
##   "once": Gespräche, die genau einmal kommen (der Reihe nach). "if" = nur wenn die Bedingung gilt.
##           Solange eins davon offen ist, steht ein gelbes „!“ über der Figur.
##   "chat": kleine Plaudereien, eine zufällig, wenn nichts Neues ansteht.
## Funkel, Gustl und Sir Gockel stehen im Dorf; Harald, Holger und Grimm laufen in der Gruppe mit.
##
## Ein Gespräch besteht aus Abschnitten. Es beginnt bei "start".
##   ["fuchs", "Text"]               Funkel sagt etwas
##   ["fuchs", "Text", "happy"]      … mit Stimmung: happy, laugh, surprised, angry, sad, think, shy
##   {"choice": [["Antwort", "abschnitt"], …]}   Antworten zur Wahl, springt zum Abschnitt
##   {"goto": "abschnitt"}           weiter in einem anderen Abschnitt
##   {"give": {"stone": "rubin"}}    Rohstein schenken (rubin, topas, smaragd, saphir, opal)
##   {"give": {"fichte": 3}}         Material schenken (eisen, silber, mond, fichte, eiche, glut)
##   {"set": "name"}                 Merker setzen (später als Bedingung nutzbar)
##   {"action": "grind"}             nach dem Gespräch ein Haus/Minispiel öffnen
##
## Im Text:
##   *Wort*   hervorgehoben in der Farbe der Figur
##   ~Wort~   wellt sich (Singen, Schwärmen)
##   |        kurze Sprechpause
##   {player} Name der Spielerin
## Bedingungen: has_gem, socketed, boss1, boss2 oder ein eigener Merker; "!" davor = nicht.

const TALKS := {
	# ------------------------------------------------------------- Harald, Schneeeule (Gefährte, Heiler, früher Postbote)
	"eule": {
		"once": [
			{"id": "hallo", "talk": {
				"start": [
					["eule", "Hm? |Du schaust so nachdenklich, {player}.", "think"],
					["maus", "Ich frag mich, wie ich stärker werde."],
					["eule", "Hohoho. |Nicht die Muskeln machen stark, sondern *gute Edelsteine*.", "laugh"],
					["eule", "Ein sauber geschliffener Stein in Waffe oder Rüstung, |und schon hält man viel mehr aus."],
					{"choice": [["Wo bekomme ich Steine?", "wo"], ["Weiß ich doch längst!", "alles"]]},
				],
				"wo": [
					["eule", "Rohsteine findest du draußen im *Glimmerwald*. |Geschliffen werden sie in der *Schleiferei*."],
					["eule", "Frag nach *Funkel*. Der Fuchs ist ein bisschen … |nun ja. |Begeistert.", "think"],
					{"goto": "ende"},
				],
				"alles": [
					["eule", "Längst? |Hohoho. |Das dachte ich in deinem Alter auch.", "laugh"],
					["eule", "Hör trotzdem den Leuten im Dorf zu. Jeder weiß etwas, das du nicht weißt."],
					{"goto": "ende"},
				],
				"ende": [
					["eule", "Und wenn jemand verletzt ist: |Ich bin da. |Mein Mondstab heilt fast alles."],
					["maus", "Danke, Harald!", "happy"],
				],
			}},
			{"id": "kaefer", "if": "boss1", "talk": {"start": [
				["eule", "Der *Panzerkäfer* ist besiegt? |Das muss ich sofort weitererzählen!", "surprised"],
				["eule", "Äh, ich meine … |*zustellen*. |Ganz offiziell.", "shy"],
			]}},
		],
		"chat": [
			{"start": [
				["eule", "Weißt du, was das Schwerste an meinem Beruf ist?"],
				["maus", "Die vielen Briefe?"],
				["eule", "Nein. |Mir die Namen zu merken.", "sad"],
				["eule", "Du warst … |Kessel? |Kasimir? |Ach, {player}! Natürlich.", "laugh"],
			]},
			{"start": [
				["eule", "Der Mond war heute Nacht besonders rund."],
				["eule", "Man sagt, das bringt Glück beim *Schleifen*. |Oder war es beim Kochen? |Hm.", "think"],
			]},
			{"start": [
				["eule", "Hab ich dir schon von meiner Jugend erzählt?", "think"],
				["maus", "Dreimal. |Heute."],
				["eule", "Hohoho! |Dann kennst du sie ja schon.", "laugh"],
			]},
		],
	},

	# ------------------------------------------------------------- Funkel, Fuchs und Edelsteinschleifer
	"fuchs": {
		"once": [
			{"id": "hallo", "talk": {
				"start": [
					["fuchs", "WAH! |Ein Kunde? |Ein Abenteurer? |Ein Kunde UND ein Abenteurer?!", "surprised"],
					["maus", "Äh … |ich bin {player}. Ich …"],
					["fuchs", "Ich bin *Funkel*! Edelsteinschleifer! |Bester im ganzen Dorf! |Einziger im ganzen Dorf!", "happy"],
					["fuchs", "Guck mal durch meine Lupe! |Siehst du das? |~Funkel, funkel, funkel!~", "laugh"],
					{"choice": [["Wow, wunderschön!", "schoen"], ["Bist du … okay?", "okay"]]},
				],
				"schoen": [
					["fuchs", "JA! |Endlich versteht mich jemand!", "laugh"],
					{"goto": "geschenk"},
				],
				"okay": [
					["fuchs", "Okay? |Ich bin GROSSARTIG!", "angry"],
					["fuchs", "Ich hab drei Nächte nicht geschlafen, weil ein Saphir so schön war. |Völlig normal.", "think"],
					{"goto": "geschenk"},
				],
				"geschenk": [
					["fuchs", "Hier, nimm den! Einen *Roh-Rubin*. |Schleif ihn schön, versprochen?", "happy"],
					{"give": {"stone": "rubin"}},
					["maus", "Versprochen!", "happy"],
					["fuchs", "Willst du gleich in die *Schleiferei*? Die Scheibe ist schon warm!"],
					{"choice": [["Ja, los!", "los"], ["Später.", "spaeter"]]},
				],
				"los": [
					["fuchs", "Hihi! |Mir nach!", "laugh"],
					{"action": "grind"},
				],
				"spaeter": [
					["fuchs", "Später … |später ist so weit weg …", "sad"],
				],
			}},
			{"id": "erster_stein", "if": "has_gem", "talk": {"start": [
				["fuchs", "Du hast einen Stein geschliffen?! |Zeig her, zeig her!", "surprised"],
				["fuchs", "Die Kanten! |Der Glanz! |Ich muss mich kurz setzen.", "shy"],
				["fuchs", "Jetzt setz ihn im *Heim* in eine Waffe oder Rüstung. |Dann funkelt er auch im Kampf!", "happy"],
			]}},
		],
		"chat": [
			{"start": [
				["fuchs", "Wusstest du, dass Opale nachts *singen*?", "happy"],
				["fuchs", "Okay, hab ich mir ausgedacht. |Aber stell's dir vor! |~La-la-laaa~", "laugh"],
			]},
			{"start": [
				["fuchs", "Eine Raute ist im Grunde ein Quadrat, das sich was traut.", "think"],
			]},
			{"start": [
				["fuchs", "Schleifen? |Schleifen! |Schleifen?!", "happy"],
				{"choice": [["Ja, ab in die Schleiferei!", "los"], ["Gerade nicht.", "nein"]]},
			],
			"los": [
				["fuchs", "JUHU!", "laugh"],
				{"action": "grind"},
			],
			"nein": [
				["fuchs", "Okay. |Ich warte. |…|…|Jetzt?", "sad"],
			]},
		],
	},

	# ------------------------------------------------------------- Holger, Bär (Gefährte, Holzfäller)
	"baer": {
		"once": [
			{"id": "hallo", "talk": {"start": [
				["baer", "Mmh. |Kleine Pause, {player}?"],
				["maus", "Bist du müde, Holger?", "think"],
				["baer", "Nein. |Ich mag nur Pausen.", "laugh"],
				["baer", "Wenn wir durch den Wald gehen: |Stell dich neben einen Baum, dann fällst du ihn. |Mit einer besseren *Axt* geht's schneller."],
				["baer", "Hier. |Hab noch Holz übrig."],
				{"give": {"fichte": 3}},
				["maus", "Danke, Holger!", "happy"],
				["baer", "Mmh. |Gern."],
			]}},
			{"id": "kaefer", "if": "boss1", "talk": {"start": [
				["baer", "Den Käfer haben wir verhauen. |Und du warst ganz vorne dran.", "surprised"],
				["baer", "Mmh. |Respekt, Kleine.", "happy"],
			]}},
		],
		"chat": [
			{"start": [
				["baer", "Weißt du, was ich an Bäumen mag?"],
				["maus", "Was denn?"],
				["baer", "Sie reden nicht so viel."],
				["baer", "…|…|Du bist aber auch in Ordnung.", "shy"],
			]},
			{"start": [
				["baer", "Eiche ist hart. |Glutholz ist härter.", "think"],
				["baer", "Für Glutholz brauchst du eine *Silberaxt*. |Die schmiedet man in der *Schmiede*."],
			]},
			{"start": [
				["baer", "Mmh. |Ich hab Hunger.", "sad"],
				["baer", "Honig wär jetzt gut. |Oder zwei Honig.", "think"],
			]},
		],
	},

	# ------------------------------------------------------------- Gustl, Kröte am Teich
	"kroete": {
		"once": [
			{"id": "hallo", "talk": {
				"start": [
					["kroete", "Zzz … |zzz … |hm? |Wer weckt mich?", "sad"],
					["maus", "Oh, Entschuldigung! |Ich bin {player}!", "shy"],
					["kroete", "Gustl. |Angenehm. |Nicht so laut, bitte."],
					["kroete", "Ich hüte hier den Teich. |Das heißt … |ich liege daneben."],
					{"choice": [["Klingt gemütlich!", "gemuetlich"], ["Ist das nicht langweilig?", "langweilig"]]},
				],
				"gemuetlich": [
					["kroete", "Endlich mal jemand mit Verstand.", "happy"],
					["kroete", "Wenn du angeln willst: |Die *Angelhütte* ist gleich da drüben. |Ich schau zu. |Im Liegen."],
				],
				"langweilig": [
					["kroete", "Langweilig? |Ich nenne das … |*Profi-Entspannung*.", "think"],
					["kroete", "Probier mal das Angeln an der *Angelhütte*. |Da lernt man Geduld."],
				],
			}},
		],
		"chat": [
			{"start": [
				["kroete", "Weißt du, warum der Teich so ruhig ist?"],
				["maus", "Warum?"],
				["kroete", "Weil ich hier bin. |Ich strahle Ruhe aus.", "happy"],
			]},
			{"start": [
				["kroete", "Ich hab heute schon … |zweimal geblinzelt.", "sad"],
				["kroete", "Puh. |Anstrengend."],
			]},
			{"start": [
				["kroete", "Zzz … |zzz …"],
				["maus", "Gustl?"],
				["kroete", "Zzz … |nicht jetzt … |zzz …"],
			]},
			{"start": [
				["kroete", "Du willst angeln? |Na gut. |Aber leise.", "think"],
				{"choice": [["Ja, ich angle!", "ja"], ["Lieber nicht.", "nein"]]},
			],
			"ja": [
				["kroete", "Viel Glück. |Ich drück dir die Daumen. |Gedanklich."],
				{"action": "angeln"},
			],
			"nein": [
				["kroete", "Gute Entscheidung. |Hinlegen ist auch schön.", "happy"],
			]},
		],
	},

	# ------------------------------------------------------------- Sir Gockel, Hahn und Ritter am Osttor
	"hahn": {
		"once": [
			{"id": "hallo", "talk": {
				"start": [
					["hahn", "HALT! |Wer da?!", "angry"],
					["maus", "Uah! |Ich bin's nur, {player}!", "surprised"],
					["hahn", "Ich bin *Sir Gockel*, Ritter von Kieselgrund, Hüter des Osttors, |Wecker des Morgens!", "happy"],
					["hahn", "Hinter mir liegt der *Glimmerwald*. |Dort summen die *Wespen*. |Gefährlich, sage ich dir!"],
					["hahn", "Ohne gute Steine in Waffe und Rüstung kommst du nicht weit."],
					{"choice": [["Ich habe keine Angst!", "mutig"], ["Kommst du mit?", "mit"]]},
				],
				"mutig": [
					["hahn", "Kikeriki! |Das ist der Geist einer wahren Ritterin!", "laugh"],
					["hahn", "Aber Mut allein schleift keinen Stein. |Bereite dich gut vor."],
				],
				"mit": [
					["hahn", "Ich? |Mit? |Ähm …", "surprised"],
					["hahn", "Ich muss das Tor bewachen. |Sehr wichtig. |Sehr, sehr wichtig.", "think"],
					["hahn", "Und Wespen … |kitzeln so.", "shy"],
				],
			}},
			{"id": "kaefer", "if": "boss1", "talk": {"start": [
				["hahn", "Der Panzerkäfer … |besiegt?! |Von DIR?!", "surprised"],
				["hahn", "Hiermit ernenne ich dich zur *Ehrenritterin von Kieselgrund*! |Kikerikiii!", "laugh"],
				{"set": "ehrenritterin"},
			]}},
			{"id": "koenigin", "if": "boss2", "talk": {"start": [
				["hahn", "Die *Mottenkönigin*! |Man wird Lieder über dich singen!", "happy"],
				["hahn", "Ich fang gleich an: |~Kikeriki, kikeriki, Kiesel ist stark wie nie!~", "laugh"],
				["maus", "Das reimt sich ja sogar!", "shy"],
			]}},
		],
		"chat": [
			{"start": [
				["hahn", "Ein Ritter schläft nie!"],
				["hahn", "Na gut, manchmal. |Mittags. |Kurz.", "shy"],
			]},
			{"start": [
				["hahn", "Diese Wespen! |Wenn ich nur nicht so … |beschäftigt wäre!", "angry"],
			]},
			{"start": [
				["hahn", "Merk dir: *Topas* in der Rüstung hilft gegen Wuchtschläge. |*Opal* gegen Gift!"],
				["maus", "Topas gegen Wucht, Opal gegen Gift. |Verstanden!", "happy"],
			]},
		],
	},

	# ------------------------------------------------------------- Grimm, Rabe (Gefährte, Runen und Tränke)
	"rabe": {
		"once": [
			{"id": "hallo", "talk": {
				"start": [
					["rabe", "Kraaah … |die Flamme flackert, {player}."],
					["maus", "Ist das schlimm?", "surprised"],
					["rabe", "Vielleicht. |Vielleicht ist es auch nur Wind.", "laugh"],
					["rabe", "Ich braue Tränke, deute Runen, |und ich sehe … |Dinge."],
					{"choice": [["Was siehst du?", "sehen"], ["Du bist unheimlich.", "unheimlich"]]},
				],
				"sehen": [
					["rabe", "Ich sehe … |eine Königin. |Tief in einer Höhle. |Mit Flügeln aus Staub.", "think"],
					["rabe", "Sie wartet. |Und sie ist nicht erfreut."],
					["maus", "Das klingt nicht gut …", "sad"],
					["rabe", "Darum: |Schleif deine Steine *scharf*."],
					{"goto": "ende"},
				],
				"unheimlich": [
					["rabe", "Kra-ha-ha! |Danke sehr.", "laugh"],
					["rabe", "Die meisten laufen weg. |Du bleibst. |Das gefällt mir."],
					{"goto": "ende"},
				],
				"ende": [
					["rabe", "Wenn du Tränke brauen willst: |In der *Kräuterhütte* zeig ich dir, wie. |Bring Pilze mit. |Viele Pilze."],
				],
			}},
			{"id": "koenigin", "if": "boss2", "talk": {"start": [
				["rabe", "Die Königin ist fort. |Die Flamme brennt wieder ruhig.", "happy"],
				["rabe", "Ich hab's ja gewusst. |…|Na gut, ich hab's gehofft.", "shy"],
			]}},
		],
		"chat": [
			{"start": [
				["rabe", "Die Flamme sagt: |Heute wird ein guter Tag."],
				["maus", "Wirklich?", "happy"],
				["rabe", "Nein. |Sie sagt gar nichts. |Es ist eine Flamme.", "laugh"],
			]},
			{"start": [
				["rabe", "Runen sind wie Edelsteine. |Ein falscher Schnitt, |und alles ist verdorben.", "think"],
			]},
			{"start": [
				["rabe", "Kraaah … |hast du *Pilze* gesehen?"],
				["rabe", "Für meinen Trank. |Und für mein Abendessen.", "shy"],
			]},
		],
	},
}
