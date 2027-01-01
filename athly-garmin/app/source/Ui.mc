import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Desenho de texto centralizado que cabe em telas redondas e quadradas.
module Ui {
    const BRAND = 0x0EA5E9;

    function str(id as ResourceId) as String {
        return WatchUi.loadResource(id) as String;
    }

    function clear(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
    }

    // Largura útil para texto centrado que vai de y - half a y + half: 80% da tela, ou menos perto
    // do topo e da base de uma tela redonda.
    function widthAt(dc as Graphics.Dc, y as Number, half as Number) as Number {
        var width = dc.getWidth();
        var limit = width * 80 / 100;
        if (System.getDeviceSettings().screenShape != System.SCREEN_SHAPE_ROUND) {
            return limit;
        }
        var radius = width / 2;
        var far = (y - dc.getHeight() / 2).abs() + half;
        if (far >= radius) {
            return width / 4;
        }
        var chord = (2 * Math.sqrt(radius * radius - far * far)).toNumber() - width * 2 / 100;
        return chord < limit ? chord : limit;
    }

    // Texto quebrado em linhas para caber na largura da tela naquela altura e em `maxHeight`.
    function text(
        dc as Graphics.Dc,
        y as Number,
        font as Graphics.FontType,
        value as String,
        color as Graphics.ColorType,
        maxHeight as Number
    ) as Void {
        // A letra ocupa ~2/3 da altura da fonte.
        var line = dc.getFontHeight(font);
        var fitted = Graphics.fitTextToArea(value, font, widthAt(dc, y, line / 3), maxHeight, true);
        if (fitted != null && fitted.find("\n") != null) {
            // Duas linhas ou mais chegam mais perto da borda.
            fitted = Graphics.fitTextToArea(value, font, widthAt(dc, y, line * 5 / 6), maxHeight, true);
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            dc.getWidth() / 2,
            y,
            font,
            fitted == null ? value : fitted,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    // Tela de mensagem: texto principal e, opcionalmente, uma dica menor embaixo.
    function message(dc as Graphics.Dc, primary as String, secondary as String?) as Void {
        var height = dc.getHeight();
        clear(dc);
        text(dc, height * 42 / 100, Graphics.FONT_SMALL, primary, Graphics.COLOR_WHITE, height * 45 / 100);
        if (secondary != null) {
            text(dc, height * 78 / 100, Graphics.FONT_XTINY, secondary, Graphics.COLOR_LT_GRAY, height * 15 / 100);
        }
    }
}
