import Toybox.Application;
import Toybox.Lang;

// Cópia da corrida em andamento, "ck" = [id, título, cabeçalho], regravada a cada minuto e a cada
// volta. Se o app fechar no meio (bateria, erro), a próxima abertura oferece enviar o que foi
// gravado; salvar ou descartar normalmente apaga a cópia. Os blocos da rota são os da RunQueue.
module RunCheckpoint {
    const KEY = "ck";

    function save(id as String, title as String, header as Dictionary) as Void {
        put(KEY, [id, title, header] as Array<Application.Storage.ValueType>);
    }

    // [id, título, cabeçalho], ou null.
    function load() as Array? {
        var value = Application.Storage.getValue(KEY);
        return value instanceof Array && (value as Array).size() == 3 ? value as Array : null;
    }

    function clear() as Void {
        Application.Storage.deleteValue(KEY);
    }

    // Põe a corrida interrompida na fila de envio. false se não couber (a cópia continua).
    function recover(now as Number) as Boolean {
        var saved = load();
        if (saved == null) {
            return false;
        }
        if (!RunQueue.enqueue(saved[0] as String, saved[2] as Dictionary, now, saved[1] as String)) {
            return false;
        }
        clear();
        RunQueue.setLastEvent(RunQueue.EVENT_QUEUED, 0);
        UploadRules.scheduleRetries();
        return true;
    }

    function discard() as Void {
        var saved = load();
        if (saved != null) {
            // Sem cabeçalho na fila: apaga os blocos até faltar um, inclusive os gravados depois do
            // último checkpoint.
            RunQueue.removeFiles(saved[0] as String);
        }
        clear();
    }

    // Grava sem abrir espaço: um checkpoint não pode apagar uma corrida que espera envio.
    function put(key as String, value as Application.Storage.ValueType) as Boolean {
        try {
            Application.Storage.setValue(key, value);
            return true;
        } catch (e) {
            return false;
        }
    }
}
