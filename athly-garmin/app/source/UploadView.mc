import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Números da corrida que acabou de ser salva.
class RunSummary {
    var seconds as Number = 0;
    var meters as Float = 0.0;
    var onTarget as Number = 0;
    var targeted as Number = 0;

    function initialize(run as RunSession) {
        var info = run.info;
        if (info != null && info.timerTime != null) {
            seconds = (info.timerTime as Number) / 1000;
        }
        if (info != null && info.elapsedDistance != null) {
            meters = info.elapsedDistance as Float;
        }
        var player = run.player;
        if (player != null) {
            onTarget = player.onTarget;
            targeted = player.targeted;
        }
    }
}

// Depois de salvar (ou pelo item "A enviar" do menu): envia a fila na hora, em primeiro plano, e
// mostra o resultado, com o resumo da corrida quando ela acabou de ser salva. Se falhar, a fila fica e o segundo plano tenta a cada 5 min.
class UploadView extends WatchUi.View {
    private var _saved as Boolean;
    private var _summary as RunSummary?;
    private var _uploader as Uploader?;
    private var _status as Number? = null;

    // saved: a corrida acabou de ser salva e entrou na fila (false: curta demais ou sem espaço).
    function initialize(saved as Boolean, summary as RunSummary?) {
        View.initialize();
        _summary = summary;
        _saved = saved;
    }

    function onShow() as Void {
        if (_uploader == null && _status == null) {
            _uploader = new Uploader(method(:onDone));
            (_uploader as Uploader).start();
        }
    }

    function onDone(status as Number) as Void {
        _uploader = null;
        _status = status;
        if (RunQueue.size() > 0) {
            UploadRules.scheduleRetries();
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var title = _saved ? Ui.str(Rez.Strings.RunSaved) : lastRunProblem();
        var detail;
        var color = Graphics.COLOR_WHITE;
        if (_uploader != null) {
            detail = Ui.str(Rez.Strings.Uploading);
        } else if (_status == UploadRules.UPLOAD_OK || (_status == UploadRules.UPLOAD_NOTHING_TO_SEND && RunQueue.size() == 0)) {
            detail = Ui.str(Rez.Strings.UploadSent);
            color = Graphics.COLOR_GREEN;
        } else if (_status != null && ErrorMap.isPhoneError(_status as Number)) {
            detail = Ui.str(Rez.Strings.UploadLater);
            color = Graphics.COLOR_YELLOW;
        } else if (_status == UploadRules.UPLOAD_NOTHING_TO_SEND) {
            detail = Ui.str(Rez.Strings.ErrUnpaired);
            color = Graphics.COLOR_YELLOW;
        } else {
            detail = Lang.format(Ui.str(Rez.Strings.UploadError), [_status == null ? 0 : _status]);
            color = Graphics.COLOR_YELLOW;
        }
        if (_saved && _summary != null) {
            drawSummary(dc, _summary as RunSummary, title, detail, color);
            return;
        }
        Ui.message(dc, title, null);
        var height = dc.getHeight();
        Ui.text(dc, height * 68 / 100, Graphics.FONT_TINY, detail, color, height * 14 / 100);
        if (color == Graphics.COLOR_GREEN) {
            // Chegou à Athly; falta o atleta confirmar o treino no popup do iPhone.
            Ui.text(dc, height * 82 / 100, Graphics.FONT_XTINY, Ui.str(Rez.Strings.ConfirmInApp), Graphics.COLOR_LT_GRAY, height * 10 / 100);
        }
    }

    private function drawSummary(dc as Graphics.Dc, summary as RunSummary, title as String, detail as String, color as Graphics.ColorType) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        Ui.text(dc, height * 14 / 100, Graphics.FONT_XTINY, title, Graphics.COLOR_LT_GRAY, height * 9 / 100);
        Ui.text(dc, height * 28 / 100, Graphics.FONT_LARGE, (summary.meters / 1000.0).format("%.2f") + " km", Graphics.COLOR_WHITE, height * 18 / 100);
        var average = PaceMath.average(summary.seconds * 1000, summary.meters);
        var line = RunView.clock(summary.seconds);
        if (average != null) {
            line += "   " + PaceMath.format(average) + " /km";
        }
        Ui.text(dc, height * 44 / 100, Graphics.FONT_SMALL, line, Graphics.COLOR_WHITE, height * 13 / 100);
        if (summary.targeted > 0) {
            Ui.text(dc, height * 58 / 100, Graphics.FONT_SMALL,
                Lang.format(Ui.str(Rez.Strings.OnTarget), [summary.onTarget, summary.targeted]), Graphics.COLOR_GREEN, height * 13 / 100);
        }
        Ui.text(dc, height * 72 / 100, Graphics.FONT_XTINY, detail, color, height * 10 / 100);
        if (color == Graphics.COLOR_GREEN) {
            Ui.text(dc, height * 81 / 100, Graphics.FONT_XTINY, Ui.str(Rez.Strings.RunAwaitingApp), Graphics.COLOR_LT_GRAY, height * 10 / 100);
        }
    }

    // Título quando a corrida não entrou na fila.
    private function lastRunProblem() as String {
        var event = RunQueue.lastEvent();
        if (event != null && event[0] == RunQueue.EVENT_TOO_SHORT) {
            return Ui.str(Rez.Strings.RunTooShort);
        }
        if (event != null && event[0] == RunQueue.EVENT_NO_ROOM) {
            return Ui.str(Rez.Strings.RunNoRoom);
        }
        return Ui.str(Rez.Strings.ToSendTitle);
    }
}

class UploadDelegate extends WatchUi.BehaviorDelegate {
    function initialize(view as UploadView) {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        WorkoutMenu.show();
        return true;
    }

    function onBack() as Boolean {
        WorkoutMenu.show();
        return true;
    }
}
