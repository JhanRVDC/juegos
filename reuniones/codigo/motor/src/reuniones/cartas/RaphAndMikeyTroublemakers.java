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

public final class RaphAndMikeyTroublemakers extends CardImpl {

    public RaphAndMikeyTroublemakers(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{5}{R/G}{R/G}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.MUTANT);
        this.subtype.add(SubType.NINJA);
        this.subtype.add(SubType.TURTLE);
        this.power = new MageInt(7);
        this.toughness = new MageInt(7);
        this.addAbility(TrampleAbility.getInstance());
        this.addAbility(HasteAbility.getInstance());
        this.addAbility(new AttacksTriggeredAbility(new RaphAndMikeyEffect(), false));
    }

    private RaphAndMikeyTroublemakers(final RaphAndMikeyTroublemakers card) {
        super(card);
    }

    @Override
    public RaphAndMikeyTroublemakers copy() {
        return new RaphAndMikeyTroublemakers(this);
    }
}

class RaphAndMikeyEffect extends OneShotEffect {
    RaphAndMikeyEffect() {
        super(Outcome.PutCreatureInPlay);
        staticText = "reveal cards from the top of your library until you reveal a creature card. Put that card onto the battlefield tapped and attacking and the rest on the bottom of your library in a random order";
    }

    private RaphAndMikeyEffect(final RaphAndMikeyEffect e) {
        super(e);
    }

    @Override
    public RaphAndMikeyEffect copy() {
        return new RaphAndMikeyEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        Cards seen = new CardsImpl();
        Card hit = null;
        for (Card card : player.getLibrary().getCards(game)) {
            seen.add(card);
            if (card.isCreature(game)) {
                hit = card;
                break;
            }
        }
        player.revealCards(source, seen, game);
        if (hit != null) {
            player.moveCards(hit, Zone.BATTLEFIELD, source, game, true, false, false, null);
            Permanent p = CardUtil.getPermanentFromCardPutToBattlefield(hit, game);
            if (p != null) {
                game.getCombat().addAttackingCreature(p.getId(), game);
            }
            seen.retainZone(Zone.LIBRARY, game);
        }
        player.putCardsOnBottomOfLibrary(seen, game, source, false);
        return true;
    }
}
