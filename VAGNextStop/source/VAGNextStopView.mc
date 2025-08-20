// import Toybox.Graphics;
// import Toybox.WatchUi;

using Toybox.Lang as Lang;
using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.Position as Pos;
using Toybox.Communications as Comm;
using Toybox.System as Sys;

class VAGNextStopView extends Ui.View {

    // UI-State
    var _status = "Warte auf GPS…";
    var _stopName = null; //string
    var _error = null; //string

    var _lastLat = 0.0;
    var _lastLon = 0.0;

    
    function initialize() {
        View.initialize();
    }

    function onShow() {
        Pos.enableLocationEvents(Pos.LOCATION_ONE_SHOT, method(:onPosition));
    }

    // function onHide() {
    //     Pos.disableLocationEvents();
    // }

    function onUpdate(dc as Gfx.Dc) {
        dc.setColor(Gfx.COLOR_WHITE, Gfx.COLOR_BLACK);
        dc.clear();

        // Einfacher Text-Renderer
        var cx = dc.getWidth()/2;
        dc.drawText(cx, 38, Gfx.FONT_SMALL, _status, Gfx.TEXT_JUSTIFY_CENTER);
        if (_stopName != null) {
            dc.drawText(cx, 78, Gfx.FONT_SMALL, _stopName, Gfx.TEXT_JUSTIFY_CENTER);
        } else if (_error != null) {
            dc.drawText(cx, 78, Gfx.FONT_SMALL, _error, Gfx.TEXT_JUSTIFY_CENTER);
        }
    }

    function onPosition(loc as Pos.Info) as Void {
        if (loc != null) {
            var myPosition = loc.position.toDegrees();
            var lat = myPosition[0];
            var lon = myPosition[1];
            _lastLat = lat;
            _lastLon = lon;

            _status = "Suche Haltestellen…";
            Ui.requestUpdate();

            _fetchStops(lat.toFloat(), lon.toFloat());
        } else {
            _status = "";
            _error = "Keine Position (draußen probieren?)";
            Ui.requestUpdate();
        }
    }

    function _fetchStops(lat, lon) as Void {
        var url = "https://start.vag.de/dm/api/v1/haltestellen.json/VAG/location";

        var params = {
            "lat" => lat,
            "lon" => lon,
            "distance" => 500,
            "format" => "json"
        };

        var options = {
            :method => Comm.HTTP_REQUEST_METHOD_GET,
            :headers => { 
                "Content-Type" => Comm.REQUEST_CONTENT_TYPE_JSON
                },
            :responseType => Comm.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };

        var responseCallback = method(:_onStopsResponse);

        Comm.makeWebRequest(url, params, options, responseCallback);
    }

// Accurate Haversine formula for distance between two lat/lon points in degrees, using Math.toRadians
function distance(lat1, lon1, lat2, lon2) {
    var R = 6371000.0; // Earth radius in meters
    var lat1Rad = Math.toRadians(lat1);
    var lon1Rad = Math.toRadians(lon1);
    var lat2Rad = Math.toRadians(lat2);
    var lon2Rad = Math.toRadians(lon2);
    var dLat = lat2Rad - lat1Rad;
    var dLon = lon2Rad - lon1Rad;
    var a = Math.pow(Math.sin(dLat / 2), 2) +
            Math.cos(lat1Rad) * Math.cos(lat2Rad) *
            Math.pow(Math.sin(dLon / 2), 2);
    var c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return R * c;
}

    function _onStopsResponse(code as Lang.Number, data as Null or Lang.Dictionary or Lang.String) as Void {
        if (code == 200 && data != null) {
            var list = null;

            if (data.hasKey("Haltestellen")) {
                list = data["Haltestellen"];
            } else if (data.hasKey("HaltestellenResponse") &&
                       data["HaltestellenResponse"].hasKey("Haltestellen")) {
                list = data["HaltestellenResponse"]["Haltestellen"];
            }

            if (list != null && list.size() > 0) {
                var best = null;
                var bestDist = 999999.0;
                for (var i = 0; i < list.size(); i += 1) {
                    var h = list[i];
                    if (h.hasKey("Latitude") && h.hasKey("Longitude")) {
                        var hLat = h["Latitude"] + 0.0; // ensure Float
                        var hLon = h["Longitude"] + 0.0;
                        System.println("lat1=" + _lastLat + " lon1=" + _lastLon +
                                       " lat2=" + hLat + " lon2=" + hLon);
                        // Pass degrees directly to distance
                        var d = distance(_lastLat, _lastLon, hLat, hLon);
                        System.println("dist=" + d.format("%d"));
                        if (d < bestDist) {
                            bestDist = d;
                            best = h;
                        }
                    }
                }
                if (best != null && best.hasKey("Haltestellenname")) {
                    _status = "Nächste Haltestelle:";
                    _stopName = best["Haltestellenname"];
                } else {
                    _status = "";
                    _error = "Keine passende Haltestelle gefunden.";
                }
            } else {
                _status = "";
                _error = "Keine Haltestelle im Umkreis.";
            }
        } else {
            _status = "";
            _error = "Netzfehler (HTTP " + code + ")";
        }
        Ui.requestUpdate();
    }
}
/*
    function _onStopsResponse(code as Lang.Number, data as Null or Lang.Dictionary or Lang.String) as Void {
    if (code == 200 && data != null) {
        var list = data["Haltestellen"];
        if (list != null && list.size() > 0) {

            var myPos = { :latitude => _lastLat, :longitude => _lastLon };
            var best = null;
            var bestDist = 999999.0;

            foreach (h in list) {
                if (h.hasKey("Latitude") && h.hasKey("Longitude")) {
                    var pos = { :latitude => h["Latitude"], :longitude => h["Longitude"] };
                    var d = Pos.distance(myPos, pos); // Meter
                    if (d < bestDist) {
                        bestDist = d;
                        best = h;
                    }
                }
            }

            if (best != null) {
                _status = "Nächste Haltestelle:";
                _stopName = best["Haltestellenname"];
            }
        }
    }
}   
*/
 /*


    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.MainLayout(dc));
    }

    // Called when this View is brought to the foreground. Restore
    // the state of this View and prepare it to be shown. This includes
    // loading resources into memory.
    function onShow() as Void {
    }

    // Update the view
    function onUpdate(dc as Dc) as Void {
        // Call the parent onUpdate function to redraw the layout
        View.onUpdate(dc);
    }

    // Called when this View is removed from the screen. Save the
    // state of this View here. This includes freeing resources from
    // memory.
    function onHide() as Void {
    }
*/

