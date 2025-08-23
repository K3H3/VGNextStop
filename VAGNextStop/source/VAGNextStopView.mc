using Toybox.Lang as Lang;
using Toybox.WatchUi as Ui;
using Toybox.Graphics as Gfx;
using Toybox.Position as Pos;
using Toybox.Communications as Comm;
using Toybox.System as Sys;

class VAGNextStopView extends Ui.View {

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
        var cx = dc.getWidth() / 2;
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

    function haversineDistance(lat1, lon1, lat2, lon2) {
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
            System.println(data.toString());
            var list = null;
            var stopsWithDistance = [];

            if (data.hasKey("Haltestellen")) {
                list = data["Haltestellen"];
            } else if (data.hasKey("HaltestellenResponse") &&
                       data["HaltestellenResponse"].hasKey("Haltestellen")) {
                list = data["HaltestellenResponse"]["Haltestellen"];
            }

            if (list != null && list.size() > 0) {
                var bestStopName = null;
                var bestDist = 999999.0;
                for (var i = 0; i < list.size(); i += 1) {
                    var tempStopName = list[i];
                    if (tempStopName.hasKey("Latitude") && tempStopName.hasKey("Longitude")) {
                        var tempStopNameLat = tempStopName["Latitude"] + 0.0; // ensure Float
                        var tempStopNameLon = tempStopName["Longitude"] + 0.0;
                        // Pass degrees directly to distance
                        var d = haversineDistance(_lastLat, _lastLon, tempStopNameLat, tempStopNameLon);
                        stopsWithDistance.add({
                            "distance" => d,
                            "stopName" => tempStopName["Haltestellenname"],
                            "VGNId" => tempStopName["VGNKennung"],
                            "VAGKennung" => tempStopName["VAGKennung"],
                            "products" => tempStopName["Produkte"]
                        });


                        if (d < bestDist) {
                            bestDist = d;
                            bestStopName = tempStopName;
                        }
                    }
                }

                // Only sort if more than 5 entries
                if (stopsWithDistance.size() > 5) {
                    var n = stopsWithDistance.size();
                    for (var j = 0; j < n - 1; j += 1) {
                        for (var k = 0; k < n - j - 1; k += 1) {
                            if (stopsWithDistance[k]["distance"] > stopsWithDistance[k + 1]["distance"]) {
                                var temp = stopsWithDistance[k];
                                stopsWithDistance[k] = stopsWithDistance[k + 1];
                                stopsWithDistance[k + 1] = temp;
                            }
                        }
                    }
                }

                var sortedStopsStr = "";
                var maxPrint = (stopsWithDistance.size() < 5) ? stopsWithDistance.size() : 5;
                for (var idx = 0; idx < maxPrint; idx += 1) {
                    sortedStopsStr += stopsWithDistance[idx].toString() + " ";
                }
                System.println("Sorted Stops: " + sortedStopsStr);

                if (bestStopName != null && bestStopName.hasKey("Haltestellenname")) {
                    _status = "Nächste Haltestelle:";
                    _stopName = bestStopName["Haltestellenname"];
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
