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

public final class WinterCynicalOpportunist extends CardImpl {

    public WinterCynicalOpportunist(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.CREATURE}, "{2}{B}{G}");
        this.supertype.add(SuperType.LEGENDARY);
        this.subtype.add(SubType.HUMAN);
        this.subtype.add(SubType.WARLOCK);
        this.power = new MageInt(2);
        this.toughness = new MageInt(5);
        this.addAbility(DeathtouchAbility.getInstance());
        this.addAbility(new AttacksTriggeredAbility(new MillCardsControllerEffect(3), false));
        this.addAbility(new BeginningOfEndStepTriggeredAbility(new WinterCynicalOpportunistEffect()).setAbilityWord(AbilityWord.DELIRIUM));
    }

    private WinterCynicalOpportunist(final WinterCynicalOpportunist card) {
        super(card);
    }

    @Override
    public WinterCynicalOpportunist copy() {
        return new WinterCynicalOpportunist(this);
    }
}

class WinterCynicalOpportunistEffect extends OneShotEffect {
    WinterCynicalOpportunistEffect() {
        super(Outcome.PutCardInPlay);
        staticText = "you may exile any number of cards from your graveyard with four or more card types among them. If you do, put a permanent card from among them onto the battlefield with a finality counter on it";
    }

    private WinterCynicalOpportunistEffect(final WinterCynicalOpportunistEffect e) {
        super(e);
    }

    @Override
    public WinterCynicalOpportunistEffect copy() {
        return new WinterCynicalOpportunistEffect(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        if (types(player.getGraveyard(), game) < 4) {
            return false;
        }
        TargetCard target = new TargetCardInYourGraveyard(0, Integer.MAX_VALUE, new FilterCard("cards with four or more card types among them"));
        target.withNotTarget(true);
        player.choose(Outcome.Exile, player.getGraveyard(), target, source, game);
        Cards cards = new CardsImpl(target.getTargets());
        if (types(cards, game) < 4) {
            return false;
        }
        player.moveCards(cards, Zone.EXILED, source, game);
        cards.retainZone(Zone.EXILED, game);
        if (cards.count(new FilterPermanentCard(), game) < 1) {
            return true;
        }
        TargetCard one = new TargetCardInExile(new FilterPermanentCard("permanent card to put onto the battlefield"));
        one.withNotTarget(true);
        player.choose(Outcome.PutCardInPlay, cards, one, source, game);
        Card card = game.getCard(one.getFirstTarget());
        if (card != null) {
            game.setEnterWithCounters(card.getId(), new Counters().addCounter(CounterType.FINALITY.createInstance()));
            player.moveCards(card, Zone.BATTLEFIELD, source, game);
        }
        return true;
    }

    private static int types(Cards cards, Game game) {
        return (int) cards.getCards(game).stream().flatMap(c -> c.getCardType(game).stream()).distinct().count();
    }
}
