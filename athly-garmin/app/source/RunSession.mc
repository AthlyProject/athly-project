import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

enum {
    RUN_READY,
    RUN_RECORDING,
    RUN_PAUSED,
    RUN_FINISHED
}

// Uma corrida no app: grava o FIT da Garmin (ActivityRecording — vai para o Garmin Connect como
// qualquer corrida, com uma volta por passo), alimenta o Recorder (rota + passos para a Athly), o
// pace de 30 s e o Player, e vibra nas trocas de passo e quando o pace ou a FC sai do alvo.
class RunSession {
    const CHECKPOINT_SEC = 60;
    const PAUSE_REMINDER_SEC = 60;
    // Pausa esquecida de verdade: para de vibrar e poupa bateria.
    const MAX_PAUSE_REMINDERS = 10;
    const SPLIT_SHOWN_SEC = 5;
    const DONE_PROMPT_SEC = 20;

    var state as Number = RUN_READY;
    var player as Player?;
    // Três medidas do pace, da mais rápida à mais estável: número grande (~3 s), cor e régua (10 s),
    // vibração (30 s).
    var livePace as LivePace = new LivePace();
    var zonePace as PaceWindow = new PaceWindow(10);
    var pace as PaceWindow = new PaceWindow(30);
    // Último Activity.Info lido (a tela mostra tempo, distância, FC).
    var info as Activity.Info?;
    var gpsQuality as Number = Position.QUALITY_NOT_AVAILABLE;
    // Limites das zonas de FC (HrZones), lidos uma vez ao abrir; null sem perfil.
    var hrZones as Array<Number>? = null;
    // START sem GPS: avisou, e o próximo START começa assim mesmo.
    var gpsWarning as Boolean = false;
    // Plano inteiro, para o resumo da tela de pronto; null numa corrida livre.
    var steps as Array<Dictionary>?;
    var autoLap as AutoLap = new AutoLap();

    private var _title as String;
    private var _workoutId as String?;
    private var _session as ActivityRecording.Session?;
    private var _recorder as Recorder = new Recorder();
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _checkpointAt as Number = 0;
    private var _pausedAt as Number = 0;
    private var _reminders as Number = 0;
    private var _splitUntil as Number = 0;
    private var _doneUntil as Number = 0;

    // planSteps: WorkoutPlan.expand do plano; null numa corrida livre.
    function initialize(title as String, workoutId as String?, planSteps as Array<Dictionary>?) {
        _title = title;
        _workoutId = workoutId;
        steps = planSteps;
        if (planSteps != null) {
            player = new Player(planSteps);
        }
    }

    function title() as String {
        return _title;
    }

    // Liga GPS e FC já na tela de "pronto", para o GPS achar posição antes do início.
    function open() as Void {
        hrZones = HrZones.load();
        if (player != null) {
            (player as Player).hrZones = hrZones;
        }
        enableLocation();
        Sensor.setEnabledSensors([Sensor.SENSOR_HEARTRATE] as Array<Sensor.SensorType>);
        _timer.start(method(:tick), 1000, true);
    }

    // Sem opções o relógio usa só GPS L1, bem pior que a corrida nativa (todos os sistemas ou
    // multibanda): a distância oscila e o pace junto. Pede a melhor configuração disponível. SatIQ
    // fica de fora: troca para L1 para poupar bateria, e o pace é o que importa aqui.
    (:typecheck(false))
    private function enableLocation() as Void {
        if (Position has :hasConfigurationSupport) {
            var configs = [] as Array;
            if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5) {
                configs.add(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5);
            }
            if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1) {
                configs.add(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1);
            }
            configs.add(Position.CONFIGURATION_GPS_GALILEO);
            configs.add(Position.CONFIGURATION_GPS_GLONASS);
            for (var i = 0; i < configs.size(); i++) {
                if (Position.hasConfigurationSupport(configs[i])) {
                    Position.enableLocationEvents({
                        :acquisitionType => Position.LOCATION_CONTINUOUS,
                        :configuration => configs[i],
                    }, method(:onPosition));
                    return;
                }
            }
        } else if (Position has :CONSTELLATION_GALILEO) {
            try {
                Position.enableLocationEvents({
                    :acquisitionType => Position.LOCATION_CONTINUOUS,
                    :constellations => [Position.CONSTELLATION_GPS, Position.CONSTELLATION_GALILEO],
                }, method(:onPosition));
                return;
            } catch (e instanceof Lang.InvalidValueException) {
                // Combinação não suportada: cai no GPS puro abaixo.
            }
        }
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
    }

    function close() as Void {
        _timer.stop();
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        Sensor.setEnabledSensors([] as Array<Sensor.SensorType>);
    }

    function onPosition(location as Position.Info) as Void {
        if (location.accuracy != null) {
            gpsQuality = location.accuracy;
        }
        if (hasGps()) {
            gpsWarning = false;
        }
    }

    function hasGps() as Boolean {
        return gpsQuality >= Position.QUALITY_USABLE;
    }

    // START na tela de pronto: sem GPS, o primeiro toque só avisa (a rota e o pace começariam
    // errados); o segundo começa.
    function requestStart() as Void {
        if (!hasGps() && !gpsWarning) {
            gpsWarning = true;
            pulse([250, 250]);
            WatchUi.requestUpdate();
            return;
        }
        start();
    }

    // Km recém-fechado numa corrida livre, para mostrar a parcial.
    function isShowingSplit() as Boolean {
        return Time.now().value() < _splitUntil;
    }

    // Treino acabou de terminar: a tela pergunta se salva ou continua.
    function isPromptingDone() as Boolean {
        return Time.now().value() < _doneUntil;
    }

    function dismissDone() as Void {
        _doneUntil = 0;
        WatchUi.requestUpdate();
    }

    function start() as Void {
        var now = Time.now().value();
        if (state == RUN_READY) {
            _session = ActivityRecording.createSession({
                :sport => Activity.SPORT_RUNNING,
                :subSport => Activity.SUB_SPORT_GENERIC,
                :name => _title,
            });
            (_session as ActivityRecording.Session).start();
            state = RUN_RECORDING;
            _checkpointAt = now;
            _recorder.onTimerStart(now);
            if (player != null) {
                var p = player as Player;
                handle(p.start(0, 0.0));
                var step = p.current();
                _recorder.onWorkoutStarted(_workoutId as String, step != null ? step["intensity"] as Number? : null);
            } else {
                pulse([250]);
            }
        } else if (state == RUN_PAUSED) {
            (_session as ActivityRecording.Session).start();
            state = RUN_RECORDING;
            _recorder.onTimerResume(now);
        }
        WatchUi.requestUpdate();
    }

    function pause() as Void {
        if (state != RUN_RECORDING) {
            return;
        }
        (_session as ActivityRecording.Session).stop();
        state = RUN_PAUSED;
        livePace.reset();
        _pausedAt = Time.now().value();
        _reminders = 0;
        _doneUntil = 0;
        _recorder.onTimerPause(_pausedAt);
        _recorder.checkpoint(_title);
        WatchUi.requestUpdate();
    }

    // Botão de volta: num treino avança o passo; numa corrida livre (ou depois do treino), volta.
    function lap() as Void {
        if (state != RUN_RECORDING) {
            return;
        }
        var now = Time.now().value();
        if (player != null && !(player as Player).isDone()) {
            var current = currentProgress();
            handle((player as Player).advance(current[0] as Number, current[1] as Float));
        } else {
            addFreeLap(now);
            pulse([250]);
        }
        WatchUi.requestUpdate();
    }

    private function addFreeLap(now as Number) as Void {
        (_session as ActivityRecording.Session).addLap();
        _recorder.onTimerLap(now);
        saveCheckpoint(now);
    }

    private function saveCheckpoint(now as Number) as Void {
        _checkpointAt = now;
        _recorder.checkpoint(_title);
    }

    // Salva o FIT da Garmin e põe a corrida na fila da Athly. Devolve se entrou na fila.
    function save() as Boolean {
        var queued = false;
        if (_session != null) {
            var session = _session as ActivityRecording.Session;
            if (session.isRecording()) {
                session.stop();
            }
            session.save();
            queued = _recorder.finish(Time.now().value(), _title);
        }
        _session = null;
        state = RUN_FINISHED;
        close();
        return queued;
    }

    function discard() as Void {
        if (_session != null) {
            var session = _session as ActivityRecording.Session;
            if (session.isRecording()) {
                session.stop();
            }
            session.discard();
            _recorder.discard();
        }
        _session = null;
        state = RUN_FINISHED;
        close();
    }

    function tick() as Void {
        var current = Activity.getActivityInfo();
        info = current;
        if (current != null && state != RUN_READY) {
            var now = Time.now().value();
            _recorder.compute(current, now);
            if (state == RUN_RECORDING) {
                var progress = currentProgress();
                pace.add(progress[0] as Number, progress[1] as Float);
                zonePace.add(progress[0] as Number, progress[1] as Float);
                livePace.add(current.currentSpeed);
                if (player != null) {
                    handle((player as Player).update(progress[0] as Number, progress[1] as Float, pace.secPerKm(), current.currentHeartRate));
                } else if (autoLap.update(progress[0] as Number, progress[1] as Float)) {
                    addFreeLap(now);
                    _splitUntil = now + SPLIT_SHOWN_SEC;
                    pulse([250, 250]);
                    tone(Attention has :TONE_LAP ? Attention.TONE_LAP : null);
                }
                if (now - _checkpointAt >= CHECKPOINT_SEC) {
                    saveCheckpoint(now);
                }
            } else if (state == RUN_PAUSED) {
                remindPaused(now);
            }
        }
        WatchUi.requestUpdate();
    }

    // Pausa esquecida: vibra a cada minuto, também com o menu de pausa aberto.
    private function remindPaused(now as Number) as Void {
        if (_reminders < MAX_PAUSE_REMINDERS && now - _pausedAt >= (_reminders + 1) * PAUSE_REMINDER_SEC) {
            _reminders++;
            pulse([250, 250]);
        }
    }

    // Pace do número grande: o de agora, ou a média de 10 s num relógio sem velocidade atual.
    function shownPace() as Number? {
        return livePace.hasReading() ? livePace.secPerKm() : zonePace.secPerKm();
    }

    // [cronômetro ms, distância m] do último Activity.Info.
    private function currentProgress() as Array {
        var timerMs = info != null && info.timerTime != null ? info.timerTime as Number : 0;
        var distance = info != null && info.elapsedDistance != null ? info.elapsedDistance as Float : 0.0;
        return [timerMs, distance];
    }

    // Cada aviso tem a sua vibração, para dar para reconhecer sem olhar nem ouvir:
    //   novo passo longo-curto · acelere três curtos · segure um longo · fim do passo um curto ·
    //   treino concluído dois longos
    private function handle(events as Number) as Void {
        var now = Time.now().value();
        if (events & PlayerEvent.STEP_CHANGED) {
            var p = player as Player;
            if (p.index() > 0 && _session != null) {
                (_session as ActivityRecording.Session).addLap();
                var step = p.current();
                _recorder.onStepChanged(now, step != null ? step["intensity"] as Number? : null);
                saveCheckpoint(now);
            }
            pace.reset();
            zonePace.reset();
            pulse([700, 200]);
            tone(Attention has :TONE_LAP ? Attention.TONE_LAP : null);
        }
        if (events & PlayerEvent.DONE) {
            if (_session != null) {
                (_session as ActivityRecording.Session).addLap();
                _recorder.onStepChanged(now, null);
                saveCheckpoint(now);
            }
            if ((player as Player).stepCount() > 0) {
                _doneUntil = now + DONE_PROMPT_SEC;
            }
            pulse([700, 700]);
            tone(Attention has :TONE_SUCCESS ? Attention.TONE_SUCCESS : null);
        }
        if (events & PlayerEvent.STEP_ENDING) {
            pulse([250]);
        }
        if (events & PlayerEvent.TOO_SLOW) {
            pulse([120, 120, 120]);
        }
        if (events & PlayerEvent.TOO_FAST) {
            pulse([800]);
        }
    }

    // Toques em ms, com um intervalo curto entre eles.
    private function pulse(pulses as Array<Number>) as Void {
        if (!(Attention has :vibrate)) {
            return;
        }
        var profile = [] as Array<Attention.VibeProfile>;
        for (var i = 0; i < pulses.size(); i++) {
            if (i > 0) {
                profile.add(new Attention.VibeProfile(0, 150));
            }
            profile.add(new Attention.VibeProfile(100, pulses[i]));
        }
        Attention.vibrate(profile);
    }

    private function tone(tone as Attention.Tone?) as Void {
        if (tone != null && Attention has :playTone) {
            Attention.playTone(tone);
        }
    }
}
