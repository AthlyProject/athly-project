import Toybox.Lang;

// Volta automática por km numa corrida livre. Sem sensores nem tela, para dar para testar.
class AutoLap {
    const LAP_M = 1000;

    // Último km fechado e o tempo dele, para a tela.
    var km as Number = 0;
    var splitSec as Number = 0;
    private var _markMs as Number = 0;

    // Uma vez por segundo, com o cronômetro rodando: true quando fecha um km.
    function update(timerMs as Number, distance as Float) as Boolean {
        var reached = (distance / LAP_M).toNumber();
        if (reached <= km) {
            return false;
        }
        // GPS que volta depois de um túnel pode pular mais de um km: divide o tempo entre eles.
        splitSec = (timerMs - _markMs) / 1000 / (reached - km);
        km = reached;
        _markMs = timerMs;
        return true;
    }
}
