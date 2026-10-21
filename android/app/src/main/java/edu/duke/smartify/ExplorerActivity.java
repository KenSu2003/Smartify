package edu.duke.smartify;

import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.view.ViewGroup;
import android.webkit.*;
import android.widget.*;
import java.io.IOException;

public final class ExplorerActivity extends Activity {
  private WebView web;

  @Override
  public void onCreate(Bundle state) {
    super.onCreate(state);
    LinearLayout layout = new LinearLayout(this);
    layout.setOrientation(LinearLayout.VERTICAL);
    layout.setBackgroundColor(Color.rgb(11, 13, 16));
    layout.setFitsSystemWindows(true);
    Button back = new Button(this);
    back.setText("‹  Bracelet");
    back.setAllCaps(false);
    back.setOnClickListener(v -> finish());
    layout.addView(back, new LinearLayout.LayoutParams(-1, 56));
    web = new WebView(this);
    web.setBackgroundColor(Color.rgb(11, 13, 16));
    web.getSettings().setJavaScriptEnabled(true);
    web.getSettings().setDomStorageEnabled(true);
    web.getSettings().setAllowFileAccess(false);
    web.getSettings().setAllowContentAccess(false);
    web.setWebViewClient(
        new WebViewClient() {
          @Override
          public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
            return true;
          }

          @Override
          public WebResourceResponse shouldInterceptRequest(
              WebView view, WebResourceRequest request) {
            String path = request.getUrl().getPath();
            if (!"appassets.androidplatform.net".equals(request.getUrl().getHost())
                || path == null
                || !path.startsWith("/explorer/")
                || path.contains(".."))
              return new WebResourceResponse(
                  "text/plain", "UTF-8", new java.io.ByteArrayInputStream(new byte[0]));
            try {
              String ext = path.substring(path.lastIndexOf('.') + 1);
              String mime =
                  ext.equals("js")
                      ? "application/javascript"
                      : ext.equals("css")
                          ? "text/css"
                          : ext.equals("html") ? "text/html" : "application/octet-stream";
              return new WebResourceResponse(mime, "UTF-8", getAssets().open(path.substring(1)));
            } catch (IOException e) {
              return new WebResourceResponse("text/plain", "UTF-8", null);
            }
          }
        });
    layout.addView(web, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1));
    setContentView(layout);
    web.loadUrl("https://appassets.androidplatform.net/explorer/index.html");
  }

  @Override
  protected void onDestroy() {
    web.destroy();
    super.onDestroy();
  }
}
