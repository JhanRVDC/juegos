package reuniones;

import mage.game.Game;
import mage.game.GameState;
import mage.players.Player;

import java.util.*;

/** Volver atras: se apunta la mesa antes de cada jugada y se recupera si te arrepientes. */
final class Atras {
    private static final int MAX = 20;
    /** partida -> sus marcas, la ultima al final; solo las del turno en curso */
    private static final Map<UUID, Deque<Marca>> MARCAS = Collections.synchronizedMap(new WeakMap());

    private static final class WeakMap extends LinkedHashMap<UUID, Deque<Marca>> {
        @Override
        protected boolean removeEldestEntry(Map.Entry<UUID, Deque<Marca>> e) {
            return size() > 4;
        }
    }

    private static final class Marca {
        final UUID quien;
        final GameState estado;
        final int turno;
        final Object paso;
        final String valor;

        Marca(UUID quien, Game g) {
            this.quien = quien;
            this.estado = g.getState().copy();
            this.turno = g.getTurnNum();
            this.paso = g.getTurnStepType();
            this.valor = g.getState().getValue(true, g);
        }
    }

    private Atras() {
    }

    static String pide(Game game, Player p, String op, int n) {
        Deque<Marca> l = MARCAS.computeIfAbsent(game.getId(), k -> new ArrayDeque<>());
        if (op.equals("turno")) {
            if (n < 0 || n > 3 || !game.canRollbackTurns(n)) {
                return "No se puede volver tan atras.";
            }
            l.clear();
            game.informPlayers("A mano: " + p.getLogName() + " vuelve al principio " + (n == 0 ? "del turno" : n == 1 ? "del turno anterior" : "de hace " + n + " turnos"));
            game.rollbackTurns(n);
            return null;
        }
        if (!p.isWaitingForPriority()) {
            return op.equals("marca") ? null : "espera";
        }
        if (op.equals("marca")) {
            p.queueGameThreadAction(g -> {
                if (!g.getStack().isEmpty() || !g.isActivePlayer(p.getId())) {
                    return;
                }
                l.removeIf(m -> m.turno != g.getTurnNum());
                l.addLast(new Marca(p.getId(), g));
                while (l.size() > MAX) {
                    l.removeFirst();
                }
            });
            return null;
        }
        Marca m = l.peekLast();
        // dentro de la misma fase: mas alla hay que volver al principio de un turno
        if (m == null || !m.quien.equals(p.getId()) || m.turno != game.getTurnNum() || m.paso != game.getTurnStepType()) {
            return "nada";
        }
        p.queueGameThreadAction(g -> {
            if (l.peekLast() != m || !g.getStack().isEmpty() || m.turno != g.getTurnNum() || m.paso != g.getTurnStepType()) {
                return;
            }
            // las jugadas que se cancelaron no cambiaron nada: se sigue hasta una que si
            String ahora = g.getState().getValue(true, g);
            Marca cual = l.removeLast();
            while (cual.valor.equals(ahora) && !l.isEmpty() && l.peekLast().turno == m.turno && l.peekLast().paso == m.paso) {
                cual = l.removeLast();
            }
            if (cual.valor.equals(ahora)) {
                return;
            }
            g.getState().restore(cual.estado, false);
            g.getState().getPlayerList().setCurrent(g.getState().getPlayerByOrderId());
            for (Player q : g.getPlayers().values()) {
                q.setStoredBookmark(-1);
            }
            g.applyEffects();
            g.informPlayers("A mano: " + p.getLogName() + " deshace su ultima jugada");
        });
        return null;
    }
}
