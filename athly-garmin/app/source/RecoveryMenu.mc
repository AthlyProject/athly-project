import Toybox.Lang;
import Toybox.WatchUi;

// O app fechou no meio de uma corrida (bateria, erro): envia à Athly o que foi gravado até o último
// checkpoint, ou descarta. BACK deixa para depois.
module RecoveryMenu {
    function show() as Void {
        var saved = RunCheckpoint.load();
        if (saved == null) {
            WorkoutMenu.showMenu();
            return;
        }
        var header = saved[2] as Dictionary;
        var menu = new WatchUi.Menu2({ :title => Rez.Strings.Unfinished });
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.UnfinishedSend, label(header), :send, null));
        menu.addItem(new WatchUi.MenuItem(Rez.Strings.Discard, null, :discard, null));
        WatchUi.switchToView(menu, new RecoveryDelegate(), WatchUi.SLIDE_IMMEDIATE);
    }

    // "5.24 km · 27:10"
    function label(header as Dictionary) as String {
        var meters = header["distance"] as Float;
        var seconds = (header["timer"] as Float).toNumber();
        return (meters / 1000.0).format("%.2f") + " km · " + RunView.clock(seconds);
    }
}

class RecoveryDelegate extends WatchUi.Menu2InputDelegate {
    private var _confirmDiscard as Boolean = false;

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :send) {
            if (RunCheckpoint.recover(Toybox.Time.now().value())) {
                var upload = new UploadView(true, null);
                WatchUi.switchToView(upload, new UploadDelegate(upload), WatchUi.SLIDE_IMMEDIATE);
            } else {
                item.setSubLabel(Rez.Strings.RunNoRoom);
                WatchUi.requestUpdate();
            }
            return;
        }
        if (!_confirmDiscard) {
            _confirmDiscard = true;
            item.setSubLabel(Rez.Strings.DiscardConfirm);
            WatchUi.requestUpdate();
            return;
        }
        RunCheckpoint.discard();
        WorkoutMenu.showMenu();
    }

    function onBack() as Void {
        WorkoutMenu.showMenu();
    }
}
