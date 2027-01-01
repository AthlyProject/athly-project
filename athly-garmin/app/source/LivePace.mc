import Toybox.Lang;

// Pace de agora: velocidade atual do relógio (Activity.Info.currentSpeed) na média dos últimos 3 s,
// arredondada para 5 s/km — rápida para o número grande, mas oscila demais para cor e vibração
// (essas usam PaceWindow).
class LivePace {
    const SAMPLES = 3;
    const ROUND_SEC = 5;
    // Mais lento que ~33 min/km é parado: o pace não diz nada.
    const MIN_SPEED = 0.5;

    private var _speeds as Array<Float> = [] as Array<Float>;

    function reset() as Void {
        _speeds = [] as Array<Float>;
    }

    // Uma vez por segundo, em m/s; null quando o relógio não tem leitura.
    function add(speed as Float?) as Void {
        if (speed == null) {
            reset();
            return;
        }
        _speeds.add(speed);
        if (_speeds.size() > SAMPLES) {
            _speeds = _speeds.slice(1, null);
        }
    }

    // false: sem velocidade atual, a tela usa a média de 10 s.
    function hasReading() as Boolean {
        return _speeds.size() > 0;
    }

    // s/km, ou null parado.
    function secPerKm() as Number? {
        var sum = 0.0;
        for (var i = 0; i < _speeds.size(); i++) {
            sum += _speeds[i];
        }
        if (_speeds.size() == 0 || sum / _speeds.size() < MIN_SPEED) {
            return null;
        }
        var pace = 1000.0 * _speeds.size() / sum;
        return (pace / ROUND_SEC + 0.5).toNumber() * ROUND_SEC;
    }
}
