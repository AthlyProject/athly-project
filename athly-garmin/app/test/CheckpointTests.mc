import Toybox.Activity;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Test;

// Roda o Recorder de `from` a `to` segundos a 3 m/s, com GPS.
function record(recorder as Recorder, from as Number, to as Number) as Void {
    var info = new Activity.Info();
    info.timerState = Activity.TIMER_STATE_ON;
    info.currentLocation = new Position.Location({ :latitude => -23.5, :longitude => -46.6, :format => :degrees });
    info.currentLocationAccuracy = Position.QUALITY_GOOD;
    for (var t = from; t <= to; t++) {
        info.timerTime = t * 1000;
        info.elapsedDistance = t * 3.0;
        recorder.compute(info, 1000 + t);
    }
}

(:test)
function interruptedRunIsRecoveredFromCheckpoint(logger as Logger) as Boolean {
    Application.Storage.clearValues();
    var recorder = new Recorder();
    recorder.onTimerStart(1000);
    record(recorder, 0, 30);
    // Curta demais: ainda não guarda nada.
    recorder.checkpoint("Livre");
    Test.assert(RunCheckpoint.load() == null);
    record(recorder, 31, 100);
    recorder.checkpoint("Livre");

    // O app fechou aqui: o que ficou no Storage vai para a fila.
    Test.assert(RunCheckpoint.recover(5000));
    Test.assert(RunCheckpoint.load() == null);
    Test.assertEqual(RunQueue.size(), 1);
    var header = RunQueue.header("1000") as Dictionary;
    Test.assertEqual(header["parts"] as Number, 1);
    Test.assertEqual(header["end"] as Number, 1100);
    Test.assertEqual((header["laps"] as Array).size(), 1);
    // Um ponto a cada 2 s, de 0 a 100.
    Test.assertEqual((RunQueue.block("1000", 0) as ByteArray).size(), 51 * TrackCodec.POINT_BYTES);
    Application.Storage.clearValues();
    return true;
}

(:test)
function savingAfterCheckpointKeepsTheWholeRun(logger as Logger) as Boolean {
    Application.Storage.clearValues();
    var recorder = new Recorder();
    recorder.onTimerStart(1000);
    record(recorder, 0, 100);
    recorder.checkpoint("Livre");
    record(recorder, 101, 200);
    Test.assert(recorder.finish(1201, "Livre"));
    Test.assert(RunCheckpoint.load() == null);
    var header = RunQueue.header("1000") as Dictionary;
    Test.assertEqual((header["laps"] as Array).size(), 1);
    Test.assertEqual((RunQueue.block("1000", 0) as ByteArray).size(), 101 * TrackCodec.POINT_BYTES);
    Application.Storage.clearValues();
    return true;
}

(:test)
function discardedRunLeavesNothingBehind(logger as Logger) as Boolean {
    Application.Storage.clearValues();
    var recorder = new Recorder();
    recorder.onTimerStart(1000);
    record(recorder, 0, 100);
    recorder.checkpoint("Livre");
    recorder.discard();
    Test.assert(RunCheckpoint.load() == null);
    Test.assert(RunQueue.block("1000", 0) == null);
    Test.assertEqual(RunQueue.size(), 0);
    Application.Storage.clearValues();
    return true;
}

(:test)
function startingANewRunQueuesTheInterruptedOne(logger as Logger) as Boolean {
    Application.Storage.clearValues();
    var first = new Recorder();
    first.onTimerStart(1000);
    record(first, 0, 100);
    first.checkpoint("Livre");
    var second = new Recorder();
    second.onTimerStart(9000);
    Test.assertEqual(RunQueue.size(), 1);
    Test.assert((RunQueue.queue()[0][0] as String).equals("1000"));
    Application.Storage.clearValues();
    return true;
}
