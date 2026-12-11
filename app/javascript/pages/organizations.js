await google.maps.importLibrary("marker");
await google.maps.importLibrary("drawing");

function initMap(){
    const location = document.getElementById("organization_location");
    const org = JSON.parse(location.value.replace("(", "[").replace(")", "]"));
    const pos = {lat: org[0], lng: org[1]};

    const map = new google.maps.Map(document.getElementById('map'), {
      center: pos,
      zoom: 16,
      mapId: 'FARM2_MAP'
    });

    const marker = new google.maps.marker.AdvancedMarkerElement({
      position: pos,
      gmpDraggable: true,
      map: map
    });

    marker.addListener("dragend", function(event) {
      location.value = `(${event.latLng.lat().toFixed(6)}, ${event.latLng.lng().toFixed(6)})`;
    });
}

// 地図はタブの中にあるため、非表示のタブで初期化すると Google Maps がエラーになる。
// 入力エラーで別のタブを開いて表示したときは、地図のタブを初めて開いたときに初期化する
export const init = () => {
  const pane = document.getElementById("map").closest(".tab-pane");
  if (!pane || pane.classList.contains("active")) {
    initMap();
    return;
  }

  const button = document.querySelector(`[data-bs-target="#${pane.id}"]`);
  button.addEventListener("shown.bs.tab", () => initMap(), { once: true });
};
