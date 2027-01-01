import Toybox.Lang;

// Eventos devolvidos por Player.update/advance (bits).
module PlayerEvent {
    const NONE = 0;
    // Começou o próximo passo (vibrar, nova volta no FIT, nova volta para a Athly).
    const STEP_CHANGED = 1;
    // Faltam 5 s ou 50 m para o fim do passo.
    const STEP_ENDING = 2;
    // Fora do alvo de pace ou de FC por tempo suficiente (ver Player): acelerar / segurar.
    const TOO_SLOW = 4;
    const TOO_FAST = 8;
    // Último passo terminou: a corrida continua gravando, sem alvo.
    const DONE = 16;
}

// Executa os passos de um WorkoutPlan.expand. Sem acesso a sensores nem tela: recebe tempo de
// cronômetro (ms), distância (m) e pace de 30 s a cada segundo, e devolve eventos — por isso dá
// para testar. Tempo de cronômetro não anda na pausa, então pausar não encurta o passo.
class Player {
    const ENDING_SEC = 5;
    const ENDING_M = 50;
    const ALERT_AFTER_SEC = 10;
    const ALERT_EVERY_SEC = 30;
    // No começo do passo a média ainda não vale: sem cor (média de 10 s) e sem avisos (de 30 s).
    const COLOR_SETTLE_SEC = 10;
    const SETTLE_SEC = 15;
    // A FC demora a responder à mudança de ritmo: mais folga no começo do passo e entre avisos.
    const HR_SETTLE_SEC = 60;
    const HR_ALERT_AFTER_SEC = 20;
    const HR_ALERT_EVERY_SEC = 60;
    // Tela de apresentação do passo, e quando a tela principal passa a mostrar o próximo.
    const INTRO_SEC = 4;
    const PREVIEW_SEC = 10;
    const PREVIEW_M = 100;

    // Zonas de FC do relógio, para passos que só trazem o número da zona (RunSession preenche).
    var hrZones as Array<Number>? = null;
    // Passos com alvo já terminados, e quantos tiveram a média dentro dele (resumo da corrida).
    var targeted as Number = 0;
    var onTarget as Number = 0;

    private var _steps as Array<Dictionary>;
    private var _index as Number = -1;
    private var _stepTimer0 as Number = 0;
    private var _stepDistance0 as Float = 0.0;
    private var _warned as Boolean = false;
    private var _outSince as Number? = null;
    private var _lastAlert as Number? = null;
    private var _done as Boolean = false;
    // Último progresso, para a tela.
    private var _timerMs as Number = 0;
    private var _distance as Float = 0.0;
    // FC do passo depois de HR_SETTLE_SEC.
    private var _hrSum as Number = 0;
    private var _hrCount as Number = 0;

    function initialize(steps as Array<Dictionary>) {
        _steps = steps;
    }

    function start(timerMs as Number, distance as Float) as Number {
        _timerMs = timerMs;
        _distance = distance;
        if (_steps.size() == 0) {
            _done = true;
            return PlayerEvent.DONE;
        }
        begin(0, timerMs, distance);
        return PlayerEvent.STEP_CHANGED;
    }

    function isDone() as Boolean {
        return _done;
    }

    function index() as Number {
        return _index;
    }

    function stepCount() as Number {
        return _steps.size();
    }

    function current() as Dictionary? {
        return _done || _index < 0 ? null : _steps[_index];
    }

    function next() as Dictionary? {
        return _done || _index + 1 >= _steps.size() ? null : _steps[_index + 1];
    }

    // Faixa [rápido, lento] em s/km do passo atual, ou null.
    function paceTarget() as [Number, Number]? {
        var step = current();
        if (step == null || !(step["fast"] instanceof Number) || !(step["slow"] instanceof Number)) {
            return null;
        }
        return [step["fast"] as Number, step["slow"] as Number];
    }

    // Faixa [mín, máx] em bpm do passo atual, ou null. Os limites da Athly valem mais que a zona do
    // perfil Garmin, que pode ser outra.
    function hrTarget() as [Number, Number]? {
        var step = current();
        if (step == null) {
            return null;
        }
        var min = step["minBpm"] as Number?;
        var max = step["maxBpm"] as Number?;
        if (min != null || max != null) {
            return [min != null ? min : 0, max != null ? max : HrZones.NO_MAX];
        }
        var zone = step["zone"] as Number?;
        return zone != null && hrZones != null ? HrZones.rangeOf(zone, hrZones as Array<Number>) : null;
    }

    // Segundos de cronômetro desde o início do passo.
    function stepSeconds() as Number {
        return (_timerMs - _stepTimer0) / 1000;
    }

    function isIntro() as Boolean {
        return current() != null && stepSeconds() < INTRO_SEC;
    }

    // A cor e a régua ainda não valem.
    function isSettling() as Boolean {
        return paceTarget() != null && stepSeconds() < COLOR_SETTLE_SEC;
    }

    // Pace médio do passo atual, ou null nos primeiros 50 m.
    function stepPace() as Number? {
        return current() == null ? null : PaceMath.average(_timerMs - _stepTimer0, _distance - _stepDistance0);
    }

    // Perto do fim do passo, quando há um próximo para anunciar.
    function isPreviewingNext() as Boolean {
        var step = current();
        var left = remaining();
        if (step == null || left == null || next() == null) {
            return false;
        }
        var limit = (step["by"] as Number) == WorkoutPlan.BY_TIME ? PREVIEW_SEC : PREVIEW_M;
        return (step["value"] as Number) > limit && left <= limit;
    }

    // Segundos (BY_TIME) ou metros (BY_DISTANCE) que faltam no passo; null num passo aberto.
    function remaining() as Number? {
        var step = current();
        if (step == null) {
            return null;
        }
        var by = step["by"] as Number;
        var value = step["value"] as Number;
        if (by == WorkoutPlan.BY_TIME) {
            var left = value - (_timerMs - _stepTimer0) / 1000;
            return left < 0 ? 0 : left;
        }
        if (by == WorkoutPlan.BY_DISTANCE) {
            var leftM = value - (_distance - _stepDistance0);
            return leftM < 0 ? 0 : leftM.toNumber();
        }
        return null;
    }

    // Uma vez por segundo, com o cronômetro rodando.
    function update(timerMs as Number, distance as Float, paceSecPerKm as Number?, heartRate as Number?) as Number {
        _timerMs = timerMs;
        _distance = distance;
        if (_done || _index < 0) {
            return PlayerEvent.NONE;
        }
        var step = _steps[_index];
        var by = step["by"] as Number;
        var value = step["value"] as Number;
        var events = PlayerEvent.NONE;

        if (by == WorkoutPlan.BY_TIME || by == WorkoutPlan.BY_DISTANCE) {
            var progress = by == WorkoutPlan.BY_TIME
                ? (timerMs - _stepTimer0) / 1000.0
                : distance - _stepDistance0;
            if (progress >= value) {
                return advance(timerMs, distance);
            }
            var ending = by == WorkoutPlan.BY_TIME ? ENDING_SEC : ENDING_M;
            if (!_warned && value > ending * 2 && progress >= value - ending) {
                _warned = true;
                events |= PlayerEvent.STEP_ENDING;
            }
        }
        if (heartRate != null && stepSeconds() >= HR_SETTLE_SEC) {
            _hrSum += heartRate;
            _hrCount++;
        }
        return events | targetAlert(timerMs / 1000, paceSecPerKm, heartRate);
    }

    // Botão de volta (passo aberto, ou o atleta quer pular) e fim natural do passo.
    function advance(timerMs as Number, distance as Float) as Number {
        if (_done || _index < 0) {
            return PlayerEvent.NONE;
        }
        _timerMs = timerMs;
        _distance = distance;
        scoreStep();
        if (_index + 1 >= _steps.size()) {
            _done = true;
            return PlayerEvent.DONE;
        }
        begin(_index + 1, timerMs, distance);
        return PlayerEvent.STEP_CHANGED;
    }

    private function begin(index as Number, timerMs as Number, distance as Float) as Void {
        _index = index;
        _stepTimer0 = timerMs;
        _stepDistance0 = distance;
        _warned = false;
        _outSince = null;
        _lastAlert = null;
        _hrSum = 0;
        _hrCount = 0;
    }

    // Passo terminado: a média ficou no alvo? Sem alvo ou sem medida suficiente, não conta.
    private function scoreStep() as Void {
        var target = paceTarget();
        var average = stepPace();
        if (target == null) {
            target = hrTarget();
            average = _hrCount > 0 ? _hrSum / _hrCount : null;
        }
        if (target == null || average == null) {
            return;
        }
        targeted++;
        if (PaceMath.offTarget(average, target) == 0) {
            onTarget++;
        }
    }

    // Aviso do alvo do passo: pace ou, sem ele, FC.
    private function targetAlert(nowSec as Number, pace as Number?, heartRate as Number?) as Number {
        var target = paceTarget();
        if (target != null) {
            var off = pace == null || stepSeconds() < SETTLE_SEC ? 0 : PaceMath.offTarget(pace, target);
            return sustainedAlert(nowSec, off, ALERT_AFTER_SEC, ALERT_EVERY_SEC);
        }
        var range = hrTarget();
        if (range == null) {
            return PlayerEvent.NONE;
        }
        // FC abaixo da faixa pede para acelerar: sinal trocado em relação ao pace em s/km.
        var offBpm = heartRate == null || stepSeconds() < HR_SETTLE_SEC ? 0 : -PaceMath.offTarget(heartRate, range);
        return sustainedAlert(nowSec, offBpm, HR_ALERT_AFTER_SEC, HR_ALERT_EVERY_SEC);
    }

    // off: positivo = lento demais, negativo = rápido demais, 0 = no alvo (ou sem medida). Fora por
    // `after` segundos → avisa; enquanto continuar fora, repete no máximo a cada `every`.
    private function sustainedAlert(nowSec as Number, off as Number, after as Number, every as Number) as Number {
        if (off == 0) {
            // De volta ao alvo: um novo desvio avisa de novo depois de `after`.
            _outSince = null;
            _lastAlert = null;
            return PlayerEvent.NONE;
        }
        if (_outSince == null) {
            _outSince = nowSec;
            return PlayerEvent.NONE;
        }
        if (nowSec - (_outSince as Number) < after) {
            return PlayerEvent.NONE;
        }
        if (_lastAlert != null && nowSec - (_lastAlert as Number) < every) {
            return PlayerEvent.NONE;
        }
        _lastAlert = nowSec;
        return off > 0 ? PlayerEvent.TOO_SLOW : PlayerEvent.TOO_FAST;
    }
}
