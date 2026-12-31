package reuniones.cartas;

import java.util.*;
import java.util.stream.Collectors;
import mage.MageInt;
import mage.MageObject;
import mage.MageObjectReference;
import mage.ObjectColor;
import mage.Mana;
import mage.abilities.Ability;
import mage.abilities.TriggeredAbilityImpl;
import mage.abilities.common.*;
import mage.abilities.condition.common.*;
import mage.abilities.costs.common.*;
import mage.abilities.costs.mana.*;
import mage.abilities.dynamicvalue.common.*;
import mage.abilities.effects.*;
import mage.abilities.effects.common.*;
import mage.abilities.effects.common.combat.*;
import mage.abilities.effects.common.continuous.*;
import mage.abilities.effects.common.counter.*;
import mage.abilities.effects.mana.*;
import mage.abilities.keyword.*;
import mage.abilities.effects.common.discard.DiscardEachPlayerEffect;
import mage.abilities.triggers.BeginningOfEndStepTriggeredAbility;
import mage.cards.*;
import mage.choices.*;
import mage.constants.*;
import mage.counters.*;
import mage.filter.*;
import mage.filter.common.*;
import mage.filter.predicate.*;
import mage.filter.predicate.mageobject.*;
import mage.filter.predicate.permanent.*;
import mage.game.*;
import mage.game.events.*;
import mage.game.permanent.*;
import mage.game.permanent.token.*;
import mage.game.stack.*;
import mage.players.*;
import mage.target.*;
import mage.target.common.*;
import mage.target.targetpointer.*;
import mage.util.*;
import mage.util.functions.*;
import mage.watchers.common.*;

public final class DoomsdayConfluence extends CardImpl {

    public DoomsdayConfluence(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.SORCERY}, "{X}{X}{B}");
        this.getSpellAbility().addEffect(new DoomsdayConfluenceEffect());
    }

    private DoomsdayConfluence(final DoomsdayConfluence card) {
        super(card);
    }

    @Override
    public DoomsdayConfluence copy() {
        return new DoomsdayConfluence(this);
    }
}

class DoomsdayConfluenceEffect extends OneShotEffect {
    DoomsdayConfluenceEffect() {
        super(Outcome.Benefit);
        staticText = "Choose X. You may choose the same mode more than once.<br>&bull; Each player sacrifices a nonartifact creature of their choice.<br>&bull; Create a 3/3 black Dalek artifact creature token with menace.<br>&bull; Each opponent discards a card";
    }

    private DoomsdayConfluenceEffect(final DoomsdayConfluenceEffect e) {
        super(e);
    }

    @Override
    public DoomsdayConfluenceEffect copy() {
        return new DoomsdayConfluenceEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        int x = CardUtil.getSourceCostsTag(game, source, "X", 0);
        FilterControlledCreaturePermanent filter = new FilterControlledCreaturePermanent("nonartifact creature");
        filter.add(Predicates.not(CardType.ARTIFACT.getPredicate()));
        String a = "Each player sacrifices a nonartifact creature";
        String b = "Create a 3/3 black Dalek artifact creature token with menace";
        String c = "Each opponent discards a card";
        int[] n = new int[3];
        for (int i = 0; i < x; i++) {
            Choice choice = new ChoiceImpl(true);
            choice.setMessage("Choose a mode (" + (i + 1) + " of " + x + ")");
            choice.setChoices(new LinkedHashSet<>(Arrays.asList(b, a, c)));
            if (!player.choose(Outcome.Benefit, choice, game) || choice.getChoice() == null || b.equals(choice.getChoice())) {
                n[1]++;
            } else {
                n[a.equals(choice.getChoice()) ? 0 : 2]++;
            }
        }
        for (int i = 0; i < n[0]; i++) {
            new SacrificeAllEffect(1, filter).apply(game, source);
        }
        if (n[1] > 0) {
            new DalekToken().putOntoBattlefield(n[1], game, source);
        }
        for (int i = 0; i < n[2]; i++) {
            new DiscardEachPlayerEffect(TargetController.OPPONENT).apply(game, source);
        }
        return true;
    }
}
