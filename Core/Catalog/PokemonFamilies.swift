import Foundation

/// Evolution families for "Recommended for this page" (PRD v1.4 J, signal 2: same
/// species / evolution line). The catalog has no evolution data, so this is a
/// hand-kept table of the families collectors build pages around. Names are
/// English, as printed; a Pokémon not listed simply gets no family theme.
enum PokemonFamilies {
    static let all: [[String]] = [
        ["Bulbasaur", "Ivysaur", "Venusaur"],
        ["Charmander", "Charmeleon", "Charizard"],
        ["Squirtle", "Wartortle", "Blastoise"],
        ["Caterpie", "Metapod", "Butterfree"],
        ["Weedle", "Kakuna", "Beedrill"],
        ["Pidgey", "Pidgeotto", "Pidgeot"],
        ["Pichu", "Pikachu", "Raichu"],
        ["Cleffa", "Clefairy", "Clefable"],
        ["Vulpix", "Ninetales"],
        ["Igglybuff", "Jigglypuff", "Wigglytuff"],
        ["Zubat", "Golbat", "Crobat"],
        ["Oddish", "Gloom", "Vileplume", "Bellossom"],
        ["Meowth", "Persian"],
        ["Psyduck", "Golduck"],
        ["Growlithe", "Arcanine"],
        ["Poliwag", "Poliwhirl", "Poliwrath", "Politoed"],
        ["Abra", "Kadabra", "Alakazam"],
        ["Machop", "Machoke", "Machamp"],
        ["Bellsprout", "Weepinbell", "Victreebel"],
        ["Geodude", "Graveler", "Golem"],
        ["Ponyta", "Rapidash"],
        ["Slowpoke", "Slowbro", "Slowking"],
        ["Magnemite", "Magneton", "Magnezone"],
        ["Gastly", "Haunter", "Gengar"],
        ["Onix", "Steelix"],
        ["Cubone", "Marowak"],
        ["Rhyhorn", "Rhydon", "Rhyperior"],
        ["Horsea", "Seadra", "Kingdra"],
        ["Scyther", "Scizor", "Kleavor"],
        ["Magikarp", "Gyarados"],
        ["Eevee", "Vaporeon", "Jolteon", "Flareon", "Espeon", "Umbreon", "Leafeon", "Glaceon", "Sylveon"],
        ["Omanyte", "Omastar"],
        ["Kabuto", "Kabutops"],
        ["Dratini", "Dragonair", "Dragonite"],
        ["Munchlax", "Snorlax"],
        ["Chikorita", "Bayleef", "Meganium"],
        ["Cyndaquil", "Quilava", "Typhlosion"],
        ["Totodile", "Croconaw", "Feraligatr"],
        ["Mareep", "Flaaffy", "Ampharos"],
        ["Larvitar", "Pupitar", "Tyranitar"],
        ["Treecko", "Grovyle", "Sceptile"],
        ["Torchic", "Combusken", "Blaziken"],
        ["Mudkip", "Marshtomp", "Swampert"],
        ["Ralts", "Kirlia", "Gardevoir", "Gallade"],
        ["Bagon", "Shelgon", "Salamence"],
        ["Beldum", "Metang", "Metagross"],
        ["Turtwig", "Grotle", "Torterra"],
        ["Chimchar", "Monferno", "Infernape"],
        ["Piplup", "Prinplup", "Empoleon"],
        ["Riolu", "Lucario"],
        ["Gible", "Gabite", "Garchomp"],
        ["Froakie", "Frogadier", "Greninja"],
        ["Rowlet", "Dartrix", "Decidueye"],
        ["Litten", "Torracat", "Incineroar"],
        ["Popplio", "Brionne", "Primarina"],
        ["Grookey", "Thwackey", "Rillaboom"],
        ["Scorbunny", "Raboot", "Cinderace"],
        ["Sobble", "Drizzile", "Inteleon"],
        ["Dreepy", "Drakloak", "Dragapult"],
        ["Sprigatito", "Floragato", "Meowscarada"],
        ["Fuecoco", "Crocalor", "Skeledirge"],
        ["Quaxly", "Quaxwell", "Quaquaval"],
        ["Charcadet", "Armarouge", "Ceruledge"],
    ]

    private static let index: [String: Int] = {
        var map: [String: Int] = [:]
        for (number, family) in all.enumerated() {
            for name in family { map[name] = number }
        }
        return map
    }()

    /// The whole family of a Pokémon, in evolution order, or nil if unknown.
    static func family(of pokemon: String) -> [String]? {
        index[pokemon].map { all[$0] }
    }
}
