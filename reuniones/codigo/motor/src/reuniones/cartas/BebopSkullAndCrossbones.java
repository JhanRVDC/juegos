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

public final class BebopSkullAndCrossbones extends CardImpl {

    public BebopSkullAndCrossbones(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{1}{B}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.BOAR);
        this.subtype.add(SubType.MUTANT);
        this.power = new MageInt(2);
        this.toughness = new MageInt(1);
        this.addAbility(new PartnerWithAbility("Rocksteady, Mutant Marauder"));
        this.addAbility(DeathtouchAbility.getInstance());
        this.addAbility(new DealsCombatDamageToAPlayerTriggeredAbility(new BebopEffect(), false));
    }

    private BebopSkullAndCrossbones(final BebopSkullAndCrossbones card) {
        super(card);
    }

    @Override
    public BebopSkullAndCrossbones copy() {
        return new BebopSkullAndCrossbones(this);
    }
}

class BebopEffect extends OneShotEffect {
    BebopEffect() {
        super(Outcome.DrawCard);
        staticText = "you may draw X cards, where X is the number of counters on {this}. If you do, you lose X life";
    }

    private BebopEffect(final BebopEffect e) {
        super(e);
    }

    @Override
    public BebopEffect copy() {
        return new BebopEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        Permanent me = source.getSourcePermanentOrLKI(game);
        int x = me == null ? 0 : me.getCounters(game).getTotalCount();
        if (x < 1 || !player.chooseUse(Outcome.DrawCard, "Draw " + x + " cards and lose " + x + " life?", source, game)) {
            return false;
        }
        if (player.drawCards(x, source, game) > 0) {
            player.loseLife(x, game, source, false);
        }
        return true;
    }
}
