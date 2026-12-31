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

public final class DeathInHeaven extends CardImpl {

    public DeathInHeaven(UUID ownerId, CardSetInfo setInfo) {
        super(ownerId, setInfo, new CardType[]{CardType.ENCHANTMENT}, "{3}{B}");
        this.subtype.add(SubType.SAGA);
        SagaAbility saga = new SagaAbility(this);
        saga.addChapterEffect(this, SagaChapter.CHAPTER_I, SagaChapter.CHAPTER_II, new DeathInHeavenExile(), new TargetPlayer());
        saga.addChapterEffect(this, SagaChapter.CHAPTER_III, new DeathInHeavenReturn());
        this.addAbility(saga);
    }

    private DeathInHeaven(final DeathInHeaven card) {
        super(card);
    }

    @Override
    public DeathInHeaven copy() {
        return new DeathInHeaven(this);
    }
}

class DeathInHeavenExile extends OneShotEffect {
    DeathInHeavenExile() {
        super(Outcome.Exile);
        staticText = "target player mills two cards, then exiles their graveyard";
    }

    private DeathInHeavenExile(final DeathInHeavenExile e) {
        super(e);
    }

    @Override
    public DeathInHeavenExile copy() {
        return new DeathInHeavenExile(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        Player who = game.getPlayer(getTargetPointer().getFirst(game, source));
        if (who == null) {
            return false;
        }
        who.millCards(2, source, game);
        Cards cards = new CardsImpl(who.getGraveyard());
        return cards.isEmpty() || who.moveCardsToExile(cards.getCards(game), source, game, true, CardUtil.getExileZoneId(game, source), CardUtil.getSourceName(game, source));
    }
}

class DeathInHeavenReturn extends OneShotEffect {
    DeathInHeavenReturn() {
        super(Outcome.PutCreatureInPlay);
        staticText = "put all creature cards exiled with this enchantment onto the battlefield face down under your control. They're 2/2 Cyberman artifact creatures";
    }

    private DeathInHeavenReturn(final DeathInHeavenReturn e) {
        super(e);
    }

    @Override
    public DeathInHeavenReturn copy() {
        return new DeathInHeavenReturn(this);
    }

    @Override
    public boolean apply(Game game, Ability source) {
        Player player = game.getPlayer(source.getControllerId());
        if (player == null) {
            return false;
        }
        ExileZone zone = game.getExile().getExileZone(CardUtil.getExileZoneId(game, source));
        return zone != null && Cyberman.poner(new LinkedHashSet<>(zone.getCards(StaticFilters.FILTER_CARD_CREATURE, game)), player, false, source, game);
    }
}
