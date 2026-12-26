package local.copytube;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.webkit.CookieManager;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

import org.json.JSONObject;

import java.io.IOException;
import java.io.InputStream;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/** A web view of YouTube with the same page script as the iPhone app. */
public class MainActivity extends Activity {
    private static final String YOUTUBE = "https://m.youtube.com";
    private static final String LATEST = "https://api.github.com/repos/IaMuSC/CopyTube/releases/latest";
    private WebView web;
    private FrameLayout root;
    private View fullscreen;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String script = readScript();
        web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        CookieManager.getInstance().setAcceptCookie(true);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageStarted(WebView view, String url, Bitmap icon) {
                view.evaluateJavascript(script, null);
            }
        });
        // Lets the video fill the screen.
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onShowCustomView(View view, CustomViewCallback callback) {
                fullscreen = view;
                root.addView(view, new FrameLayout.LayoutParams(-1, -1));
                setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
            }

            @Override
            public void onHideCustomView() {
                root.removeView(fullscreen);
                fullscreen = null;
                setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED);
            }
        });

        LinearLayout bar = new LinearLayout(this);
        addButton(bar, "YouTube", () -> web.loadUrl(YOUTUBE));
        addButton(bar, "Music", () -> web.loadUrl("https://music.youtube.com"));
        addButton(bar, "分類", this::chooseCategory);
        addButton(bar, "返回", () -> web.goBack());
        addButton(bar, "支持", this::chooseSupport);

        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.addView(web, new LinearLayout.LayoutParams(-1, 0, 1));
        page.addView(bar);
        // Keep clear of the status and navigation bars.
        page.setOnApplyWindowInsetsListener((view, insets) -> {
            view.setPadding(0, insets.getSystemWindowInsetTop(), 0, insets.getSystemWindowInsetBottom());
            return insets;
        });
        root = new FrameLayout(this);
        root.addView(page, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        web.loadUrl(YOUTUBE);
        new Thread(this::checkForUpdate).start();
    }

    private void checkForUpdate() {
        try (InputStream in = new URL(LATEST).openStream()) {
            JSONObject release = new JSONObject(new String(in.readAllBytes(), StandardCharsets.UTF_8));
            String tag = release.getString("tag_name");
            String installed = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
            if (!isNewer(tag.replaceFirst("^v", ""), installed)) return;
            Intent view = new Intent(Intent.ACTION_VIEW, Uri.parse(release.getString("html_url")));
            runOnUiThread(() -> {
                if (isFinishing() || isDestroyed()) return;   // closed while checking
                new AlertDialog.Builder(this).setMessage("有新版本 " + tag)
                        .setPositiveButton("查看", (dialog, i) -> startActivity(view))
                        .setNegativeButton("稍後", null).show();
            });
        } catch (Exception ignored) {
            // Offline or no release yet: ask again next time.
        }
    }

    private static boolean isNewer(String found, String installed) {
        String[] a = found.split("\\."), b = installed.split("\\.");
        for (int i = 0; i < Math.max(a.length, b.length); i++) {
            int x = i < a.length ? Integer.parseInt(a[i]) : 0, y = i < b.length ? Integer.parseInt(b[i]) : 0;
            if (x != y) return x > y;
        }
        return false;
    }

    private void addButton(LinearLayout bar, String title, Runnable action) {
        Button button = new Button(this);
        button.setText(title);
        button.setOnClickListener(v -> action.run());
        bar.addView(button, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1));
    }

    private void chooseSupport() {
        String[] names = {"支持購買 YouTube Premium", "公益捐款：創世基金會"};
        String[] links = {"https://www.youtube.com/premium", "https://www.genesis.org.tw/"};
        new AlertDialog.Builder(this).setTitle("分享學習用").setItems(names, (dialog, i) ->
                startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(links[i])))).show();
    }

    private void chooseCategory() {
        String[] names = {"哆啦A夢", "寶可夢", "戰鬥陀螺", "膽大黨", "中文學習", "日文學習", "英文學習", "韓文學習", "新聞"};
        new AlertDialog.Builder(this).setItems(names, (dialog, i) ->
                web.loadUrl(YOUTUBE + "/results?search_query=" + Uri.encode(names[i]))).show();
    }

    private String readScript() {
        try (InputStream in = getAssets().open("inject.js")) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException e) {
            throw new IllegalStateException("inject.js is missing from the build", e);
        }
    }

    @Override
    public void onBackPressed() {
        if (fullscreen != null) web.evaluateJavascript("document.exitFullscreen()", null);
        else if (web.canGoBack()) web.goBack();
        else super.onBackPressed();
    }
}
