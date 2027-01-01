import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.WatchUi;

// Tela da corrida. Página 0: o que se lê correndo — passo, quanto falta, pace de agora com a régua da
// faixa, FC e média do passo (numa corrida livre: pace, FC, cadência, tempo e distância). Página 1:
// o resto — médias, zonas, cadência, tempo, distância e próximo passo. O anel da borda é verde no
// alvo, vermelho lento, azul rápido.
// Por cima delas, por alguns segundos: passo novo, parcial do km e treino concluído; e a pausa.
// Antes de iniciar: nome e resumo do treino, GPS e "START para começar".
class RunView extends WatchUi.View {
    var page as Number = 0;
    private var _run as RunSession;

    function initialize(run as RunSession) {
        View.initialize();
        _run = run;
    }

    function onShow() as Void {
        if (_run.state == RUN_READY) {
            _run.open();
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var player = _run.player;
        if (_run.state == RUN_READY) {
            drawReady(dc);
        } else if (_run.state == RUN_PAUSED) {
            drawPaused(dc);
        } else if (_run.isPromptingDone()) {
            drawDone(dc);
        } else if (player != null && player.isIntro()) {
            drawIntro(dc, player.current() as Dictionary);
        } else if (_run.isShowingSplit()) {
            drawSplit(dc);
        } else if (page == 0) {
            drawMain(dc);
        } else {
            drawStats(dc);
        }
    }

    private function drawReady(dc as Graphics.Dc) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        Ui.text(dc, height * 26 / 100, Graphics.FONT_SMALL, _run.title(), Graphics.COLOR_WHITE, height * 24 / 100);
        var steps = _run.steps;
        if (steps != null && steps.size() > 0) {
            var minutes = (WorkoutPlan.estimateSeconds(steps) + 30) / 60;
            Ui.text(dc, height * 43 / 100, Graphics.FONT_XTINY,
                Lang.format(Ui.str(Rez.Strings.PlanSummary), [steps.size(), minutes]), Graphics.COLOR_LT_GRAY, height * 10 / 100);
        }
        var gpsOk = _run.hasGps();
        Ui.text(dc, height * 58 / 100, Graphics.FONT_MEDIUM,
            Ui.str(gpsOk ? Rez.Strings.GpsReady : Rez.Strings.GpsSearching),
            gpsOk ? Graphics.COLOR_GREEN : Graphics.COLOR_YELLOW, height * 15 / 100);
        Ui.text(dc, height * 74 / 100, Graphics.FONT_XTINY,
            Ui.str(_run.gpsWarning ? Rez.Strings.GpsWarning : Rez.Strings.PressStart),
            _run.gpsWarning ? Graphics.COLOR_YELLOW : Graphics.COLOR_LT_GRAY, height * 24 / 100);
    }

    private function drawPaused(dc as Graphics.Dc) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        drawRing(dc, Graphics.COLOR_YELLOW);
        Ui.text(dc, height * 27 / 100, Graphics.FONT_LARGE, Ui.str(Rez.Strings.PausedBig), Graphics.COLOR_YELLOW, height * 20 / 100);
        drawTotals(dc, height * 48 / 100);
        drawHints(dc, Rez.Strings.PausedResume, Rez.Strings.PausedMenu);
    }

    private function drawDone(dc as Graphics.Dc) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        drawRing(dc, Graphics.COLOR_GREEN);
        Ui.text(dc, height * 27 / 100, Graphics.FONT_MEDIUM, Ui.str(Rez.Strings.WorkoutDone), Graphics.COLOR_GREEN, height * 24 / 100);
        drawTotals(dc, height * 48 / 100);
        drawHints(dc, Rez.Strings.DoneSave, Rez.Strings.DoneContinue);
    }

    // Passo novo: nome, duração, alvo e a orientação do treinador.
    private function drawIntro(dc as Graphics.Dc, step as Dictionary) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        drawRing(dc, Ui.BRAND);
        Ui.text(dc, height * 25 / 100, Graphics.FONT_MEDIUM, WorkoutPlan.title(step), Graphics.COLOR_WHITE, height * 26 / 100);
        centered(dc, height * 47 / 100, Graphics.FONT_LARGE, durationText(step), Graphics.COLOR_WHITE);
        var target = targetText(_run.player as Player);
        if (target != null) {
            centered(dc, height * 62 / 100, Graphics.FONT_SMALL, target, Graphics.COLOR_GREEN);
        }
        if (step["notes"] instanceof String) {
            Ui.text(dc, height * 78 / 100, Graphics.FONT_XTINY, step["notes"] as String, Graphics.COLOR_LT_GRAY, height * 18 / 100);
        }
    }

    // Parcial do km que acabou de fechar numa corrida livre.
    private function drawSplit(dc as Graphics.Dc) as Void {
        var height = dc.getHeight();
        Ui.clear(dc);
        drawRing(dc, Ui.BRAND);
        centered(dc, height * 27 / 100, Graphics.FONT_MEDIUM,
            Lang.format(Ui.str(Rez.Strings.KmSplit), [_run.autoLap.km]), Graphics.COLOR_LT_GRAY);
        centered(dc, height * 50 / 100, paceFont(dc), clock(_run.autoLap.splitSec), Graphics.COLOR_WHITE);
        centered(dc, height * 74 / 100, Graphics.FONT_SMALL, clock(timerMs(_run.info) / 1000), Graphics.COLOR_LT_GRAY);
    }

    private function drawMain(dc as Graphics.Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var info = _run.info;
        var player = _run.player;
        var paceValue = _run.shownPace();
        var zonePace = _run.zonePace.secPerKm();
        var target = player != null ? player.paceTarget() : null;
        var settling = player != null && player.isSettling();
        var heartRate = info != null ? info.currentHeartRate : null;
        var hrTarget = player != null ? player.hrTarget() : null;
        var paceStatus = settling ? null : paceColor(zonePace, target);
        var ring = hrTarget != null && heartRate != null ? hrColor(heartRate, hrTarget) : paceStatus;

        Ui.clear(dc);
        if (ring != null) {
            drawRing(dc, ring);
        }

        // Perto do fim do passo, o próximo toma o lugar do nome do atual.
        var preview = player != null && player.isPreviewingNext();
        Ui.text(dc, height * 16 / 100, Graphics.FONT_XTINY,
            preview ? nextLine(player as Player) : stepLine(player),
            preview ? Graphics.COLOR_YELLOW : Graphics.COLOR_LT_GRAY, height * 9 / 100);

        // Num treino, quanto falta no passo; numa corrida livre, tempo e distância.
        var guided = player != null && !player.isDone();
        if (guided) {
            var left = (player as Player).remaining();
            centered(dc, height * 26 / 100, left != null ? Graphics.FONT_LARGE : Graphics.FONT_SMALL,
                remainingText(player as Player), Graphics.COLOR_WHITE);
        } else {
            drawTotals(dc, height * 26 / 100);
        }

        // Sempre branco: a cor vem da média de 10 s e pode discordar deste número por alguns segundos.
        centered(dc, height * 43 / 100, paceFont(dc), paceValue == null ? "--:--" : PaceMath.format(paceValue),
            Graphics.COLOR_WHITE);

        if (target != null) {
            drawGauge(dc, height * 58 / 100, settling ? null : zonePace, target, settling);
        } else {
            Ui.text(dc, height * 58 / 100, Graphics.FONT_XTINY, Ui.str(Rez.Strings.PaceNow), Graphics.COLOR_LT_GRAY, height * 7 / 100);
        }

        var hr = heartRateLabel(heartRate, hrTarget);
        var hrText = heartRate != null ? heartRate.toString() : "--";
        if (guided) {
            // Média do passo: o resultado que conta, sem a oscilação dos 30 s.
            field(dc, width * 33 / 100, height * 76 / 100, Graphics.FONT_LARGE, hrText, hr[0] as String, hr[1] as Graphics.ColorType);
            var stepPace = (player as Player).stepPace();
            field(dc, width * 67 / 100, height * 76 / 100, Graphics.FONT_LARGE,
                stepPace != null ? PaceMath.format(stepPace) : "--:--", Ui.str(Rez.Strings.StepAverage), Graphics.COLOR_LT_GRAY);
            return;
        }
        field(dc, width * 33 / 100, height * 76 / 100, Graphics.FONT_LARGE, hrText, hr[0] as String, hr[1] as Graphics.ColorType);
        var cadence = info != null ? info.currentCadence : null;
        field(dc, width * 67 / 100, height * 76 / 100, Graphics.FONT_LARGE, cadence != null ? cadence.toString() : "--",
            Ui.str(Rez.Strings.Cadence), Graphics.COLOR_LT_GRAY);
    }

    // Médias, zonas, cadência, totais e o próximo passo.
    private function drawStats(dc as Graphics.Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var info = _run.info;
        Ui.clear(dc);

        Ui.text(dc, height * 15 / 100, Graphics.FONT_XTINY, Ui.str(Rez.Strings.AvgPace), Graphics.COLOR_LT_GRAY, height * 8 / 100);
        var average = PaceMath.average(timerMs(info), distance(info));
        centered(dc, height * 28 / 100, Graphics.FONT_NUMBER_MILD, average == null ? "--:--" : PaceMath.format(average), Graphics.COLOR_WHITE);

        var zones = _run.hrZones;
        var heartRate = info != null ? info.currentHeartRate : null;
        if (zones != null) {
            drawZoneBar(dc, height * 42 / 100, heartRate != null ? HrZones.zoneOf(heartRate, zones) : 0);
        }

        var averageHr = info != null ? info.averageHeartRate : null;
        field(dc, width * 33 / 100, height * 55 / 100, Graphics.FONT_MEDIUM, averageHr != null ? averageHr.toString() : "--",
            Ui.str(Rez.Strings.AvgHeartRate), Graphics.COLOR_LT_GRAY);
        // Cadência atual, com a média no rótulo.
        var cadence = info != null ? info.currentCadence : null;
        var averageCadence = info != null ? info.averageCadence : null;
        var cadenceLabel = Ui.str(Rez.Strings.Cadence);
        field(dc, width * 67 / 100, height * 55 / 100, Graphics.FONT_MEDIUM, cadence != null ? cadence.toString() : "--",
            averageCadence != null ? cadenceLabel + " (" + averageCadence + ")" : cadenceLabel, Graphics.COLOR_LT_GRAY);

        drawTotals(dc, height * 73 / 100);

        var player = _run.player;
        if (player != null && player.next() != null) {
            Ui.text(dc, height * 84 / 100, Graphics.FONT_XTINY, nextLine(player), Graphics.COLOR_LT_GRAY, height * 9 / 100);
        }
    }

    // Tempo e distância da corrida, lado a lado.
    private function drawTotals(dc as Graphics.Dc, y as Number) as Void {
        centered(dc, y, Graphics.FONT_SMALL,
            clock(timerMs(_run.info) / 1000) + "   " + km(distance(_run.info)), Graphics.COLOR_WHITE);
    }

    private function drawHints(dc as Graphics.Dc, start as ResourceId, back as ResourceId) as Void {
        var height = dc.getHeight();
        centered(dc, height * 66 / 100, Graphics.FONT_XTINY, Ui.str(start), Graphics.COLOR_WHITE);
        centered(dc, height * 77 / 100, Graphics.FONT_XTINY, Ui.str(back), Graphics.COLOR_LT_GRAY);
    }

    private function centered(dc as Graphics.Dc, y as Number, font as Graphics.FontType, value as String, color as Graphics.ColorType) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, y, font, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // "> Recuperação 1/6": sem a palavra "próximo", que cortaria o nome do passo perto da borda.
    private function nextLine(player as Player) as String {
        var next = player.next();
        return next != null ? "> " + WorkoutPlan.title(next) : "";
    }

    // "400 m", "10:00" ou "LAP para seguir".
    private function durationText(step as Dictionary) as String {
        var by = step["by"] as Number;
        var value = step["value"] as Number;
        if (by == WorkoutPlan.BY_TIME) {
            return clock(value);
        }
        return by == WorkoutPlan.BY_DISTANCE ? value + " m" : Ui.str(Rez.Strings.LapToContinue);
    }

    // "5:05-5:25 /km", "140-155 bpm", ou null sem alvo.
    private function targetText(player as Player) as String? {
        var pace = player.paceTarget();
        if (pace != null) {
            return PaceMath.format(pace[0]) + "-" + PaceMath.format(pace[1]) + " /km";
        }
        var range = player.hrTarget();
        return range != null ? HrZones.rangeText(range) + " bpm" : null;
    }

    // Passo atual ou "Treino concluído"; numa corrida livre, o pace médio.
    private function stepLine(player as Player?) as String {
        if (player == null) {
            var average = PaceMath.average(timerMs(_run.info), distance(_run.info));
            return average != null
                ? Ui.str(Rez.Strings.AvgPace) + " " + PaceMath.format(average)
                : Ui.str(Rez.Strings.FreeRun);
        }
        if (player.isDone()) {
            return Ui.str(Rez.Strings.WorkoutDone);
        }
        var step = player.current();
        return step != null ? WorkoutPlan.title(step) : "";
    }

    // Verde na faixa, azul rápido, vermelho lento; null sem alvo de pace ou sem pace ainda.
    private function paceColor(pace as Number?, target as [Number, Number]?) as Graphics.ColorType? {
        if (pace == null || target == null) {
            return null;
        }
        var off = PaceMath.offTarget(pace, target);
        return off > 0 ? Graphics.COLOR_RED : off < 0 ? Graphics.COLOR_BLUE : Graphics.COLOR_GREEN;
    }

    // Mesmas cores para a FC: azul acima ("segure"), vermelho abaixo ("acelere").
    private function hrColor(heartRate as Number, range as [Number, Number]) as Graphics.ColorType {
        var off = PaceMath.offTarget(heartRate, range);
        return off > 0 ? Graphics.COLOR_BLUE : off < 0 ? Graphics.COLOR_RED : Graphics.COLOR_GREEN;
    }

    // Maior fonte numérica que cabe em ~24% da altura: o tamanho varia muito entre MIP e AMOLED.
    private function paceFont(dc as Graphics.Dc) as Graphics.FontType {
        var fonts = [Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM] as Array<Graphics.FontType>;
        for (var i = 0; i < fonts.size(); i++) {
            if (dc.getFontHeight(fonts[i]) <= dc.getHeight() * 24 / 100) {
                return fonts[i];
            }
        }
        return Graphics.FONT_NUMBER_MILD;
    }

    // Anel na borda (contorno arredondado em tela retangular).
    private function drawRing(dc as Graphics.Dc, color as Graphics.ColorType) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var pen = width * 3 / 100;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(pen);
        if (System.getDeviceSettings().screenShape == System.SCREEN_SHAPE_RECTANGLE) {
            dc.drawRoundedRectangle(pen / 2, pen / 2, width - pen, height - pen, width / 6);
        } else {
            dc.drawCircle(width / 2, height / 2, width / 2 - pen / 2);
        }
        dc.setPenWidth(1);
    }

    // Régua do pace: rápido (azul) | faixa (verde) | lento (vermelho), com um marcador no pace
    // atual. Embaixo, quanto está fora da faixa ("+0:12" lento, "-0:08" rápido) ou a própria faixa.
    // `settling`: começo do passo, a média ainda não vale — só a faixa, sem marcador.
    private function drawGauge(dc as Graphics.Dc, y as Number, pace as Number?, target as [Number, Number], settling as Boolean) as Void {
        var width = dc.getWidth();
        var barWidth = width * 64 / 100;
        var left = (width - barWidth) / 2;
        var barHeight = dc.getHeight() * 3 / 100;
        var top = y - barHeight / 2;
        var bandStart = left + (barWidth * PaceMath.gaugeFraction(target[0], target)).toNumber();
        var bandEnd = left + (barWidth * PaceMath.gaugeFraction(target[1], target)).toNumber();
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(left, top, bandStart - left, barHeight);
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(bandStart, top, bandEnd - bandStart, barHeight);
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(bandEnd, top, left + barWidth - bandEnd, barHeight);

        var label = PaceMath.format(target[0]) + "-" + PaceMath.format(target[1]);
        var labelColor = Graphics.COLOR_LT_GRAY;
        if (settling) {
            label = Ui.str(Rez.Strings.Settling) + " " + label;
        }
        if (pace != null) {
            var x = left + (barWidth * PaceMath.gaugeFraction(pace, target)).toNumber();
            var size = barHeight;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon([[x - size, top - size - 2], [x + size, top - size - 2], [x, top - 1]]);
            dc.fillRectangle(x - 1, top, 3, barHeight);
            var off = PaceMath.offTarget(pace, target);
            if (off != 0) {
                label = (off > 0 ? "+" : "-") + PaceMath.format(off.abs());
                labelColor = off > 0 ? Graphics.COLOR_RED : Graphics.COLOR_BLUE;
            } else {
                labelColor = Graphics.COLOR_GREEN;
            }
        }
        var labelHeight = dc.getFontHeight(Graphics.FONT_XTINY);
        Ui.text(dc, top + barHeight + labelHeight / 2, Graphics.FONT_XTINY, label, labelColor, labelHeight);
    }

    // Cinco segmentos nas cores das zonas; o da zona atual fica mais alto.
    private function drawZoneBar(dc as Graphics.Dc, y as Number, zone as Number) as Void {
        var width = dc.getWidth();
        var barWidth = width * 64 / 100;
        var gap = 3;
        var segment = (barWidth - 4 * gap) / 5;
        var left = (width - barWidth) / 2;
        var low = dc.getHeight() * 2 / 100;
        for (var z = 1; z <= 5; z++) {
            var segmentHeight = z == zone ? low * 3 : low;
            dc.setColor(HrZones.color(z), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(left + (z - 1) * (segment + gap), y - segmentHeight / 2, segment, segmentHeight);
        }
    }

    // [rótulo, cor] da FC: num passo com alvo, a faixa ("140-155") na cor do desvio; senão a zona na cor
    // dela. Sem zonas no perfil, só o rótulo "FC".
    private function heartRateLabel(heartRate as Number?, range as [Number, Number]?) as Array {
        if (range != null) {
            return [HrZones.rangeText(range),
                heartRate != null ? hrColor(heartRate, range) : Graphics.COLOR_LT_GRAY];
        }
        var zones = _run.hrZones;
        if (heartRate == null || zones == null) {
            return [Ui.str(Rez.Strings.HeartRate), Graphics.COLOR_LT_GRAY];
        }
        var zone = HrZones.zoneOf(heartRate, zones);
        return ["Z" + zone, HrZones.color(zone)];
    }

    // Valor (na cor do rótulo quando é a FC) com um rótulo pequeno embaixo, centrados em x.
    private function field(dc as Graphics.Dc, x as Number, y as Number, font as Graphics.FontType, value as String, label as String, labelColor as Graphics.ColorType) as Void {
        var valueColor = labelColor == Graphics.COLOR_LT_GRAY ? Graphics.COLOR_WHITE : labelColor;
        dc.setColor(valueColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(labelColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + dc.getFontHeight(font) * 45 / 100 + dc.getFontHeight(Graphics.FONT_XTINY) * 40 / 100,
            Graphics.FONT_XTINY, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function timerMs(info as Activity.Info?) as Number {
        return info != null && info.timerTime != null ? info.timerTime as Number : 0;
    }

    private function distance(info as Activity.Info?) as Float {
        return info != null && info.elapsedDistance != null ? info.elapsedDistance as Float : 0.0;
    }

    // 5240.0 → "5.24 km"
    private function km(meters as Float) as String {
        return (meters / 1000.0).format("%.2f") + " km";
    }

    private function remainingText(player as Player) as String {
        var step = player.current();
        var left = player.remaining();
        if (step == null || left == null) {
            return Ui.str(Rez.Strings.LapToContinue);
        }
        return (step["by"] as Number) == WorkoutPlan.BY_TIME ? clock(left) : left + " m";
    }

    // 754 → "12:34"; 3754 → "1:02:34"
    static function clock(seconds as Number) as String {
        var hours = seconds / 3600;
        var minutes = (seconds % 3600) / 60;
        var secs = seconds % 60;
        if (hours > 0) {
            return Lang.format("$1$:$2$:$3$", [hours, minutes.format("%02d"), secs.format("%02d")]);
        }
        return Lang.format("$1$:$2$", [minutes, secs.format("%02d")]);
    }
}

// START: começa / pausa (abre o menu de pausa). BACK/LAP: avança o passo ou marca volta; antes de
// começar, volta ao menu. Cima/baixo (ou deslizar): troca de página.
//
// Depois de começar, só botão físico pausa ou avança: manga, suor e chuva tocam na tela, e um toque
// também chega como onSelect (e deslizar para a direita, como onBack). Por isso os dois devolvem
// false durante a corrida: o sistema então chama onKey para o botão e onTap/onSwipe para a tela.
class RunDelegate extends WatchUi.BehaviorDelegate {
    private var _run as RunSession;
    private var _view as RunView;
    // Alguns relógios entregam o deslizar como KEY_ESC. Só o botão de verdade gera onKeyPressed;
    // num relógio que nunca o gera, qualquer KEY_ESC vale, para o botão não ficar morto.
    private var _sawPress as Boolean = false;
    private var _backPressed as Boolean = false;

    function initialize(run as RunSession, view as RunView) {
        BehaviorDelegate.initialize();
        _run = run;
        _view = view;
    }

    function onSelect() as Boolean {
        if (_run.state == RUN_READY) {
            _run.requestStart();
            return true;
        }
        return false;
    }

    function onBack() as Boolean {
        if (_run.state == RUN_READY) {
            _run.close();
            WorkoutMenu.show();
            return true;
        }
        return false;
    }

    function onKeyPressed(event as WatchUi.KeyEvent) as Boolean {
        _sawPress = true;
        if (isBack(event.getKey())) {
            _backPressed = true;
        }
        return false;
    }

    function onKey(event as WatchUi.KeyEvent) as Boolean {
        var key = event.getKey();
        if (key == WatchUi.KEY_ENTER || key == WatchUi.KEY_START) {
            startStop();
            return true;
        }
        if (isBack(key)) {
            var swipe = _sawPress && !_backPressed;
            _backPressed = false;
            if (!swipe) {
                back();
            }
            return true;
        }
        return false;
    }

    function onTap(event as WatchUi.ClickEvent) as Boolean {
        return true;
    }

    // Deslizar na vertical já chegou como onNextPage/onPreviousPage; o resto não faz nada (sem isto
    // deslizar para a direita fecharia a tela).
    function onSwipe(event as WatchUi.SwipeEvent) as Boolean {
        return true;
    }

    private function isBack(key as WatchUi.Key) as Boolean {
        return key == WatchUi.KEY_ESC || key == WatchUi.KEY_LAP;
    }

    private function startStop() as Void {
        if (_run.state == RUN_READY) {
            _run.requestStart();
        } else if (_run.state == RUN_PAUSED) {
            _run.start();
        } else if (_run.state == RUN_RECORDING) {
            var done = _run.isPromptingDone();
            _run.pause();
            PauseMenu.show(_run, done);
        }
    }

    private function back() as Void {
        if (_run.state == RUN_PAUSED) {
            PauseMenu.show(_run, false);
        } else if (_run.isPromptingDone()) {
            _run.dismissDone();
        } else {
            _run.lap();
        }
    }

    function onNextPage() as Boolean {
        _view.page = (_view.page + 1) % 2;
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        return onNextPage();
    }
}
