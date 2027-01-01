package mage.server.websocket.api;

import mage.game.match.MatchOptions;
import mage.players.Player;
import mage.players.PlayerType;
import mage.server.game.GameController;
import mage.server.solo.SoloGames;
import mage.server.websocket.rpc.RpcException;
import mage.server.websocket.rpc.RpcMethod;
import mage.view.TableView;

import java.util.*;
import java.util.concurrent.ConcurrentHashMap;

import static mage.server.websocket.rpc.RpcParam.Type.STRING;
import static mage.server.websocket.rpc.RpcParam.of;

/** Guardar y continuar partidas, solas o con amigos. Viven en el ordenador de quien lleva la sala. */
final class Partidas {
    private static final Map<String, SoloGames.SavedTable> MESAS = new ConcurrentHashMap<>();

    private Partidas() {
    }

    /** Guarda la partida como estaba al empezar este turno. Devuelve su identificador. */
    static RpcMethod guarda(ApiContext ctx) {
        return RpcMethod.named("gameSave").session(1)
                .params(of("gameId", mage.server.websocket.rpc.RpcParam.Type.UUID), of("sessionId", STRING))
                .doc("Keep the game as it was at the start of this turn.")
                .handler(call -> {
                    UUID table = SoloGames.get().tableOfGame(call.uuid(0));
                    String problem = SoloGames.get().keep(table, SoloGames.DUENO);
                    if (problem != null) {
                        throw RpcException.invalidParams(problem);
                    }
                    return table.toString();
                });
    }

    /** Cierra la partida para todos, sin que nadie pierda nada: ya esta guardada. */
    static RpcMethod cierra(ApiContext ctx) {
        return RpcMethod.named("gameClose").session(1)
                .params(of("gameId", mage.server.websocket.rpc.RpcParam.Type.UUID), of("sessionId", STRING), of("names", STRING))
                .doc("Everyone leaves a game that was saved.")
                .handler(call -> {
                    UUID game = call.uuid(0);
                    for (String name : call.string(2).split(",")) {
                        ctx.managers.userManager().getUserByName(name)
                                .ifPresent(u -> ctx.managers.gameManager().quitMatch(game, u.getId()));
                    }
                    return true;
                });
    }

    /** Prepara la mesa de una partida guardada. Los asientos de «ia» los lleva el ordenador. Devuelve la mesa. */
    static RpcMethod carga(ApiContext ctx) {
        return RpcMethod.named("gameLoad").session(1)
                .params(of("saveId", STRING), of("sessionId", STRING), of("ai", STRING))
                .doc("Set up a table for a saved game.")
                .handler(call -> {
                    SoloGames.Resume resume;
                    try {
                        resume = SoloGames.get().load(call.string(0), SoloGames.DUENO);
                    } catch (Exception e) {
                        throw RpcException.invalidParams(String.valueOf(e.getMessage()));
                    }
                    Set<String> ia = new HashSet<>(Arrays.asList(call.string(2).split(",")));
                    SoloGames.SavedTable info = resume.info;
                    String session = call.sessionId();
                    UUID room = ctx.managers.gamesRoomManager().getMainRoomId();
                    UUID tableId = null;
                    try {
                        MatchOptions options = info.options;
                        options.setPassword("");
                        options.getPlayerTypes().clear();
                        for (SoloGames.SavedSeat seat : info.seats) {
                            if (seat.human && ia.contains(seat.name)) {
                                seat.human = false;
                                seat.type = PlayerType.COMPUTER_MAD;
                                seat.skill = 2;
                            }
                            options.getPlayerTypes().add(seat.human ? PlayerType.HUMAN : seat.type);
                        }
                        TableView table = ctx.server.roomCreateTable(session, room, options);
                        tableId = table.getTableId();
                        SoloGames.get().expectResume(tableId, resume);
                        for (SoloGames.SavedSeat seat : info.seats) {
                            if (!seat.human && !ctx.server.roomJoinTable(session, room, tableId, seat.name, seat.type, Math.max(1, seat.skill), seat.deck, "")) {
                                throw new IllegalStateException(seat.name + " no se puede sentar");
                            }
                        }
                        MESAS.put(tableId.toString(), info);
                        return tableId.toString();
                    } catch (Exception e) {
                        if (tableId != null) {
                            SoloGames.get().cancelResume(tableId);
                            try {
                                ctx.server.tableRemove(session, room, tableId);
                            } catch (Exception ignore) {
                                // se queda vacia
                            }
                        }
                        throw new RpcException(RpcException.SERVER_ERROR, String.valueOf(e.getMessage()), e);
                    }
                });
    }

    /** Cada persona vuelve a su asiento, con el mazo que tenia. */
    static RpcMethod sienta(ApiContext ctx) {
        return RpcMethod.named("gameSit").session(1)
                .params(of("tableId", STRING), of("sessionId", STRING))
                .doc("Take your own seat at a saved game's table.")
                .handler(call -> {
                    SoloGames.SavedTable info = MESAS.get(call.string(0));
                    if (info == null) {
                        throw RpcException.invalidParams("Esa mesa ya no existe.");
                    }
                    String user = ctx.managers.sessionManager().getSession(call.sessionId())
                            .flatMap(s -> ctx.managers.userManager().getUser(s.getUserId())).map(mage.server.User::getName).orElse("");
                    for (SoloGames.SavedSeat seat : info.seats) {
                        if (seat.human && seat.name.equalsIgnoreCase(user)) {
                            return ctx.server.roomJoinTable(call.sessionId(), ctx.managers.gamesRoomManager().getMainRoomId(),
                                    UUID.fromString(call.string(0)), seat.name, PlayerType.HUMAN, 1, seat.deck, "");
                        }
                    }
                    throw RpcException.invalidParams("No tienes sitio en esa partida.");
                });
    }

    static RpcMethod borra(ApiContext ctx) {
        return RpcMethod.named("gameForget").session(1)
                .params(of("saveId", STRING), of("sessionId", STRING))
                .doc("Throw a saved game away.")
                .handler(call -> {
                    try {
                        return SoloGames.get().delete(call.string(0), SoloGames.DUENO);
                    } catch (Exception e) {
                        throw RpcException.invalidParams(String.valueOf(e.getMessage()));
                    }
                });
    }
}
