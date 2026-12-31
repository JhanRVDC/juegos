package reuniones;

import mage.cards.ExpansionSet;
import mage.cards.Sets;
import mage.constants.Rarity;
import reuniones.cartas.*;

/** Anade a XMage las cartas que hemos programado aparte y arranca su servidor. */
public class Principal {
    private static void pon(String set, String name, String number, Rarity rarity, Class<?> card) {
        ExpansionSet s = Sets.findSet(set);
        // si una version nueva de XMage ya la trae, manda la suya
        if (s == null || s.getSetCardInfo().stream().anyMatch(c -> c.getName().equals(name) || c.getCardNumber().equals(number))) {
            return;
        }
        s.getSetCardInfo().add(new ExpansionSet.SetCardInfo(name, number, rarity, card));
    }

    static void cartas() {
        pon("WHO", "Cyber Conversion", "38", Rarity.RARE, CyberConversion.class);
        pon("WHO", "Cybership", "177", Rarity.RARE, Cybership.class);
        pon("WHO", "The Cyber-Controller", "119", Rarity.RARE, TheCyberController.class);
        pon("WHO", "Missy", "8", Rarity.RARE, Missy.class);
        pon("WHO", "Death in Heaven", "66", Rarity.RARE, DeathInHeaven.class);
        pon("WHO", "The War Doctor", "167", Rarity.RARE, TheWarDoctor.class);
        pon("WHO", "Doomsday Confluence", "67", Rarity.RARE, DoomsdayConfluence.class);
        pon("TMT", "Raph & Mikey, Troublemakers", "167", Rarity.RARE, RaphAndMikeyTroublemakers.class);
        pon("TMT", "Mikey & Leo, Chaos & Order", "158", Rarity.RARE, MikeyAndLeoChaosAndOrder.class);
        pon("TMT", "Raph & Leo, Sibling Rivals", "166", Rarity.RARE, RaphAndLeoSiblingRivals.class);
        pon("TMT", "Groundchuck & Dirtbag", "115", Rarity.RARE, GroundchuckAndDirtbag.class);
        pon("TMT", "Dark Leo & Shredder", "142", Rarity.MYTHIC, DarkLeoAndShredder.class);
        pon("TMC", "Bebop, Skull & Crossbones", "15", Rarity.RARE, BebopSkullAndCrossbones.class);
        pon("MSC", "Loki, Lord of Misrule", "628", Rarity.MYTHIC, LokiLordOfMisrule.class);
        pon("MSC", "Willie Lumpkin, Postman", "101", Rarity.RARE, WillieLumpkinPostman.class);
        pon("DSC", "Winter, Cynical Opportunist", "7", Rarity.MYTHIC, WinterCynicalOpportunist.class);
        pon("HOB", "Uncover the Moon-Letters", "57", Rarity.RARE, UncoverTheMoonLetters.class);
    }

    public static void main(String[] a) throws Exception {
        try {
            cartas();
        } catch (Throwable t) {
            t.printStackTrace();
        }
        mage.server.Main.main(a);
    }
}
