import Toybox.Activity;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;

// Grava, para a Athly, a corrida que a RunSession está registrando: um ponto de GPS a cada 2 s (em
// blocos no Storage, ver Track), uma volta por passo do treino (o Player avisa) ou por volta do
// botão numa corrida livre, e as pausas. Ao salvar, monta o cabeçalho e põe a corrida na fila de
// envio; ao descartar, apaga tudo. O FIT da própria Garmin é gravado à parte (ActivityRecording).
class Recorder {
    const POINT_INTERVAL_SEC = 2;
    // O backend aceita até 200 voltas.
    const MAX_LAPS = 200;
    // Atividade iniciada e encerrada sem querer: não vale enviar.
    const MIN_TIMER_SEC = 60;

    private var _active as Boolean = false;
    private var _id as String = "";
    // Treino da Athly em execução (null numa corrida livre).
    private var _workoutId as String? = null;
    private var _start as Number = 0;
    private var _utcOffset as Number = 0;
    private var _lastActive as Number = 0;
    private var _workout as Boolean = false;
    private var _track as Track?;
    private var _lastPointAt as Number = -1;

    // Últimos valores do Activity.Info (os eventos de volta não trazem o Info).
    private var _distance as Float = 0.0;
    private var _timerMs as Number = 0;
    private var _hrAvg as Number? = null;
    private var _hrMax as Number? = null;

    private var _laps as Array<Dictionary> = [] as Array<Dictionary>;
    private var _lap as LapStats = new LapStats();
    private var _pauses as Array<Number> = [] as Array<Number>;
    private var _pausedAt as Number? = null;

    function isActive() as Boolean {
        return _active;
    }

    function compute(info as Activity.Info, now as Number) as Void {
        var running = info.timerState == Activity.TIMER_STATE_ON;
        if (!_active) {
            // Campo adicionado com a corrida já em andamento: começa a gravar daqui.
            if (!running) {
                return;
            }
            begin(now);
        }
        if (info.elapsedDistance != null) {
            _distance = info.elapsedDistance as Float;
        }
        if (info.timerTime != null) {
            _timerMs = info.timerTime as Number;
        }
        if (info.averageHeartRate != null) {
            _hrAvg = info.averageHeartRate;
        }
        if (info.maxHeartRate != null) {
            _hrMax = info.maxHeartRate;
        }
        if (!running) {
            return;
        }
        _lastActive = now;
        var heartRate = info.currentHeartRate;
        _lap.addHeartRate(heartRate);
        if (now - _lastPointAt >= POINT_INTERVAL_SEC) {
            samplePosition(info, now, heartRate);
        }
    }

    function onTimerStart(now as Number) as Void {
        if (!_active) {
            begin(now);
            return;
        }
        resume(now);
    }

    function onTimerResume(now as Number) as Void {
        resume(now);
    }

    function onTimerPause(now as Number) as Void {
        if (_active && _pausedAt == null) {
            _pausedAt = now - _start;
        }
    }

    // Treino da Athly: as voltas passam a ser os passos, com a intensidade de cada um.
    function onWorkoutStarted(workoutId as String, intensity as Number?) as Void {
        _workout = true;
        _workoutId = workoutId;
        _lap.intensity = intensity;
    }

    // Fim de um passo do treino (Player): a volta é o passo.
    function onStepChanged(now as Number, intensity as Number?) as Void {
        closeLap(now);
        _lap.intensity = intensity;
    }

    // Botão de volta numa corrida livre (num treino o botão avança o passo, e isso chega como
    // onStepChanged).
    function onTimerLap(now as Number) as Void {
        if (!_workout) {
            closeLap(now);
        }
    }

    // Corrida descartada: nada vai para a fila.
    function discard() as Void {
        if (!_active) {
            return;
        }
        _active = false;
        var parts = (_track as Track).finish();
        RunQueue.discardBlocks(_id, parts);
        RunCheckpoint.clear();
        reset();
    }

    // Grava a corrida como está até agora: se o app fechar no meio, dá para enviar o que já foi
    // (ver RunCheckpoint).
    function checkpoint(title as String) as Void {
        if (!_active || _timerMs / 1000 < MIN_TIMER_SEC || _lastActive <= _start) {
            return;
        }
        var laps = _laps.slice(0, null);
        var open = _lap.close(laps.size(), _lastActive - _start, _distance, _timerMs);
        if (open != null && laps.size() < MAX_LAPS) {
            laps.add(open);
        }
        RunCheckpoint.save(_id, title, header((_track as Track).persist(), laps));
    }

    // Corrida salva: finaliza e põe na fila de envio. Devolve se entrou na fila. `title` é o nome
    // mostrado no menu Corridas (não vai para o backend).
    function finish(now as Number, title as String) as Boolean {
        if (!_active) {
            return false;
        }
        _active = false;
        var track = _track as Track;
        var parts = track.finish();
        if (_timerMs / 1000 < MIN_TIMER_SEC || _lastActive <= _start) {
            RunQueue.discardBlocks(_id, parts);
            RunQueue.setLastEvent(RunQueue.EVENT_TOO_SHORT, _timerMs / 1000);
            RunCheckpoint.clear();
            reset();
            return false;
        }
        closeLap(_lastActive);
        var queued = RunQueue.enqueue(_id, header(parts, _laps), now, title);
        if (queued) {
            RunQueue.setLastEvent(RunQueue.EVENT_QUEUED, parts);
            UploadRules.scheduleRetries();
        } else {
            RunQueue.discardBlocks(_id, parts);
            RunQueue.setLastEvent(RunQueue.EVENT_NO_ROOM, 0);
        }
        RunCheckpoint.clear();
        reset();
        return queued;
    }

    // Cabeçalho no formato do POST /connect-iq/activities.
    private function header(parts as Number, laps as Array<Dictionary>) as Dictionary {
        var header = {
            "id" => _id,
            "start" => _start,
            "end" => _lastActive,
            "utcOffset" => _utcOffset,
            "distance" => _distance,
            "timer" => _timerMs / 1000.0,
            "parts" => parts,
            "laps" => laps,
            "pauses" => _pauses,
            "appVersion" => Config.APP_VERSION,
        } as Dictionary;
        if (_hrAvg != null && _hrAvg >= 20) {
            header["hrAvg"] = _hrAvg;
        }
        if (_hrMax != null && _hrMax >= 20) {
            header["hrMax"] = _hrMax;
        }
        if (_workoutId != null) {
            header["workoutId"] = _workoutId;
        }
        return header;
    }

    private function begin(now as Number) as Void {
        reset();
        // Corrida interrompida que o atleta deixou para depois: vai para a fila antes que o
        // checkpoint desta a substitua.
        if (RunCheckpoint.load() != null && !RunCheckpoint.recover(now)) {
            RunCheckpoint.discard();
        }
        _active = true;
        _start = now;
        _lastActive = now;
        _id = now.toString();
        _utcOffset = System.getClockTime().timeZoneOffset;
        _track = new Track(_id);
        _lap.begin(0, 0.0, 0);
    }

    private function resume(now as Number) as Void {
        if (_active && _pausedAt != null) {
            var resumedAt = now - _start;
            if (resumedAt > (_pausedAt as Number)) {
                _pauses.add(_pausedAt as Number);
                _pauses.add(resumedAt);
            }
            _pausedAt = null;
        }
    }

    private function closeLap(now as Number) as Void {
        if (!_active && _track == null) {
            return;
        }
        var lap = _lap.close(_laps.size(), now - _start, _distance, _timerMs);
        if (lap != null && _laps.size() < MAX_LAPS) {
            _laps.add(lap);
        }
        _lap.begin(now - _start, _distance, _timerMs);
    }

    private function samplePosition(info as Activity.Info, now as Number, heartRate as Number?) as Void {
        var location = info.currentLocation;
        var quality = info.currentLocationAccuracy;
        if (location == null || quality == null || quality < Position.QUALITY_USABLE) {
            return;
        }
        var degrees = location.toDegrees();
        (_track as Track).add(now - _start, degrees[0], degrees[1], heartRate);
        _lastPointAt = now;
    }

    private function reset() as Void {
        _id = "";
        _start = 0;
        _lastActive = 0;
        _workout = false;
        _workoutId = null;
        _track = null;
        _lastPointAt = -1;
        _distance = 0.0;
        _timerMs = 0;
        _hrAvg = null;
        _hrMax = null;
        _laps = [] as Array<Dictionary>;
        _lap = new LapStats();
        _pauses = [] as Array<Number>;
        _pausedAt = null;
    }
}

// Acumulado da volta aberta. Separado para os testes não dependerem do Activity.Info.
class LapStats {
    var intensity as Number? = null;
    private var _start as Number = 0;
    private var _distance0 as Float = 0.0;
    private var _timer0 as Number = 0;
    private var _hrSum as Number = 0;
    private var _hrCount as Number = 0;
    private var _hrMax as Number = 0;

    function begin(startOffset as Number, distance as Float, timerMs as Number) as Void {
        _start = startOffset;
        _distance0 = distance;
        _timer0 = timerMs;
        _hrSum = 0;
        _hrCount = 0;
        _hrMax = 0;
        intensity = null;
    }

    function addHeartRate(heartRate as Number?) as Void {
        if (heartRate == null || heartRate < 20 || heartRate > 250) {
            return;
        }
        _hrSum += heartRate;
        _hrCount++;
        if (heartRate > _hrMax) {
            _hrMax = heartRate;
        }
    }

    // Volta no formato do backend (ConnectIqLapDto), ou null se durou menos de 1 s de cronômetro.
    function close(index as Number, endOffset as Number, distance as Float, timerMs as Number) as Dictionary? {
        var timer = (timerMs - _timer0) / 1000.0;
        if (timer < 1.0 || endOffset < _start) {
            return null;
        }
        var lap = {
            "index" => index,
            "start" => _start,
            "end" => endOffset,
            "distance" => distance > _distance0 ? distance - _distance0 : 0.0,
            "timer" => timer,
        } as Dictionary;
        if (_hrCount > 0) {
            lap["hrAvg"] = (_hrSum + _hrCount / 2) / _hrCount;
            lap["hrMax"] = _hrMax;
        }
        if (intensity != null) {
            lap["intensity"] = intensity;
        }
        return lap;
    }
}

// Rota em blocos de TrackCodec.POINTS_PER_BLOCK pontos; cada bloco cheio vai para o Storage e sai
// da memória. Se o Storage encher, para de gravar a rota (voltas e totais continuam).
class Track {
    private var _id as String;
    private var _buffer as ByteArray? = null;
    private var _used as Number = 0;
    private var _seq as Number = 0;
    private var _ok as Boolean = true;
    // Bloco aberto que já tem uma cópia parcial no Storage (persist), ou -1.
    private var _persistedSeq as Number = -1;

    function initialize(id as String) {
        _id = id;
    }

    function add(offsetSec as Number, latitude as Double or Float, longitude as Double or Float, heartRate as Number?) as Void {
        if (!_ok) {
            return;
        }
        if (_buffer == null) {
            _buffer = new [TrackCodec.BLOCK_BYTES]b;
        }
        TrackCodec.encodePoint(_buffer as ByteArray, _used, offsetSec, latitude, longitude, heartRate);
        _used++;
        if (_used == TrackCodec.POINTS_PER_BLOCK) {
            flush();
        }
    }

    // Grava o bloco parcial e devolve quantos blocos a corrida tem.
    function finish() as Number {
        flush();
        return _seq;
    }

    // Copia o bloco aberto para o Storage sem fechá-lo (o flush grava por cima) e devolve quantos
    // blocos existem lá.
    function persist() as Number {
        if (_ok && _used > 0 && _buffer != null) {
            var data = (_buffer as ByteArray).slice(0, _used * TrackCodec.POINT_BYTES);
            if (RunCheckpoint.put(RunQueue.blockKey(_id, _seq), data)) {
                _persistedSeq = _seq;
            }
        }
        return _persistedSeq == _seq ? _seq + 1 : _seq;
    }

    private function flush() as Void {
        if (_used == 0 || _buffer == null) {
            return;
        }
        var buffer = _buffer as ByteArray;
        var data = _used == TrackCodec.POINTS_PER_BLOCK ? buffer : buffer.slice(0, _used * TrackCodec.POINT_BYTES);
        if (RunQueue.saveBlock(_id, _seq, data)) {
            _seq++;
        } else {
            _ok = false;
            // Sem espaço para o bloco inteiro: fica a cópia parcial do último checkpoint.
            if (_persistedSeq == _seq) {
                _seq++;
            }
        }
        _buffer = null;
        _used = 0;
    }
}
