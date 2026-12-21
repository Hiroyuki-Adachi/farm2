// app/javascript/controllers/personal_informations/scans.js
import QrScanner from "qr-scanner";
import "bootstrap";

export const init = () => {
  const video = document.getElementById("video");
  const resultBox = document.getElementById("result-box");
  const resultText = document.getElementById("qr-result");
  if (!video) return;

  let posting = false;
  let lastText = null;

  const scanner = new QrScanner(
    video,
    onScan,
    {
      preferredCamera: 'environment',
      highlightScanRegion: true,
      highlightCodeOutline: true,
      maxScansPerSecond: 8,
    }
  );

  // カメラを起動できないときは、理由をポップアップで表示する(#1430)
  if (!navigator.mediaDevices?.getUserMedia) {
    toast(cameraErrorMessage("NoMediaDevices"));
  } else {
    startScanner();
  }

  // qr-scanner は getUserMedia のエラーを "Camera not found." にまとめてしまうため、
  // 起動中だけ getUserMedia を包んで、qr-scanner が受け取った本当のエラーを記録する。
  // (改めてカメラを要求すると、許可確認が再表示されて応答がないまま通知できないことがある)
  async function startScanner() {
    const mediaDevices = navigator.mediaDevices;
    const hadOwn = Object.prototype.hasOwnProperty.call(mediaDevices, "getUserMedia");
    const original = mediaDevices.getUserMedia;
    let lastError = null;
    mediaDevices.getUserMedia = function(constraints) {
      return original.call(mediaDevices, constraints).catch(e => {
        lastError = e;
        throw e;
      });
    };

    try {
      await scanner.start();
    } catch (err) {
      console.error("camera start failed:", err, lastError);
      toast(cameraErrorMessage(lastError?.name || "Unknown"));
    } finally {
      if (hadOwn) {
        mediaDevices.getUserMedia = original;
      } else {
        delete mediaDevices.getUserMedia;
      }
    }
  }

  function cameraErrorMessage(name) {
    const inApp = /\bLine\/|FBAN|FBAV|Instagram/i.test(navigator.userAgent);
    const inAppHint = "LINEなどのアプリ内で開いている場合は、SafariやChromeで開き直してください。";
    let message;
    switch (name) {
      case "NoMediaDevices":
        message = `このブラウザではカメラを使えません。${inAppHint}`;
        break;
      case "NotAllowedError":
      case "SecurityError":
        message = "カメラの使用が許可されていません。ブラウザの設定で、このサイトのカメラを「許可」にしてください。";
        if (inApp) message += inAppHint;
        break;
      case "NotFoundError":
      case "OverconstrainedError":
        message = "カメラが見つかりません。";
        break;
      case "NotReadableError":
      case "AbortError":
        message = "カメラを起動できませんでした。他のアプリでカメラを使っていないか確認してください。";
        break;
      default:
        message = "カメラを起動できませんでした。";
        if (inApp) message += inAppHint;
    }
    return `${message}\n(${name})`;
  }

  async function onScan(result) {
    const text = typeof result === 'string' ? result : result?.data;
    if (!text || posting) return;
    if (text === lastText) return; // 同一内容を連続で拾った場合の暴発抑止
    lastText = text;

    // 結果の一時表示（任意）
    if (resultBox && resultText) {
      resultBox.classList.remove("d-none");
      resultText.textContent = text;
    }

    // JSON & type キーを満たす場合のみサーバへ

    let data = null;
    console.log("scanning data:", text);
    try { data = JSON.parse(text); } catch(e) { 
      console.log(e.message); 
      toast("QRコードの内容が不正です");
      return; 
    }
    if (!data || typeof data !== "object") return;

    const normalized = {
      type:    data.type || data.t,
      version: data.version || data.ver || data.v,
      id:      data.id,
      token:   data.token || data.tk,
      value:   data.value || data.val,
      exp:     data.exp || data.e, // 期限（exp: expirationの略）
    };

    if (!normalized.type) {
      toast("QRコードにタイプ情報がありません");
      return;
    }

    posting = true;
    try {
      const res = await fetch(document.getElementById("scan_path").value, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
        },
        body: JSON.stringify({ payload: normalized })
      });

      if (res.ok) {
        const json = await res.json();
        console.debug(json);

        switch (json.action) {
          case "redirect":
            await scanner.stop(); 
            video.srcObject?.getTracks().forEach(t => t.stop());
            video.srcObject = null;
            Turbo.visit(json.url);
            break;
          case "ack":
            await scanner.stop();
            video.srcObject?.getTracks().forEach(t => t.stop());
            video.srcObject = null;
            toast(json.message || "完了しました"); 
            setTimeout(() => { posting = false; }, 1200);
            break;
          default:
            toast(json.message || "処理に失敗しました");
            posting = false;
        }
      } else {
        // 4xx → エラー表示してスキャン続行
        const err = await safeJson(res);
        console.warn("scan rejected:", err);
        toast(err?.message || "読み取り内容が不正です");
        posting = false;
      }
    } catch (e) {
      console.error("scan post failed:", e);
      posting = false; // 通信失敗でも継続可能に
    }
  }

  // Turboのキャッシュ前にクリーンアップ
  document.addEventListener('turbo:before-cache', () => {
    scanner.stop();
    video.srcObject?.getTracks().forEach(t => t.stop());
    video.srcObject = null;
  }, { once: true });

  async function safeJson(res) {
    try { return await res.json(); } catch { return null; }
  }

  function toast(msg) {
    const elMsg = document.getElementById("popup_alert_message");
    const elModal = document.getElementById("popup_alert");

    if (!elMsg || !elModal) {
      console.log("[toast fallback]", msg);
      return;
    }

    elMsg.innerText = msg;
    const modal = bootstrap.Modal.getOrCreateInstance(elModal);
    modal.show();
  }
};
