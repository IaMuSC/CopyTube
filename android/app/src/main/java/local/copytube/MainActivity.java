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
import android.widget.Toast;

import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;

import org.json.JSONObject;

import java.io.IOException;
import java.io.InputStream;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Set;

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
        // Runs before the page's own scripts on every load. Older WebViews only get the second-best way.
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(web, script, Set.of("https://*.youtube.com"));
            web.setWebViewClient(new WebViewClient());
        } else {
            web.setWebViewClient(new WebViewClient() {
                @Override
                public void onPageStarted(WebView view, String url, Bitmap icon) {
                    view.evaluateJavascript(script, null);
                }
            });
        }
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
        addButton(bar, getString(R.string.categories), this::chooseCategory);
        addButton(bar, getString(R.string.back), () -> web.goBack());
        addButton(bar, getString(R.string.support), this::chooseSupport);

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
        if (getPreferences(MODE_PRIVATE).getBoolean("autoUpdate", true)) new Thread(() -> checkForUpdate(false)).start();
    }

    private void checkForUpdate(boolean byHand) {
        try (InputStream in = new URL(LATEST).openStream()) {
            JSONObject release = new JSONObject(new String(in.readAllBytes(), StandardCharsets.UTF_8));
            String tag = release.getString("tag_name");
            String installed = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
            if (!isNewer(tag.replaceFirst("^v", ""), installed)) {
                if (byHand) toast(R.string.up_to_date);
                return;
            }
            Intent view = new Intent(Intent.ACTION_VIEW, Uri.parse(release.getString("html_url")));
            runOnUiThread(() -> {
                if (isFinishing() || isDestroyed()) return;   // closed while checking
                new AlertDialog.Builder(this).setMessage(getString(R.string.new_version) + " " + tag)
                        .setPositiveButton(R.string.view, (dialog, i) -> startActivity(view))
                        .setNegativeButton(R.string.later, null).show();
            });
        } catch (Exception ignored) {
            if (byHand) toast(R.string.check_failed);   // by itself: ask again next time
        }
    }

    private void toast(int text) {
        runOnUiThread(() -> Toast.makeText(this, text, Toast.LENGTH_SHORT).show());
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
        boolean auto = getPreferences(MODE_PRIVATE).getBoolean("autoUpdate", true);
        String[] names = {getString(R.string.premium), getString(R.string.charity), getString(R.string.check_update),
                getString(auto ? R.string.auto_on : R.string.auto_off)};
        String[] links = {"https://www.youtube.com/premium", "https://www.genesis.org.tw/"};
        new AlertDialog.Builder(this).setTitle(R.string.shared).setItems(names, (dialog, i) -> {
            if (i < 2) startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(links[i])));
            else if (i == 2) new Thread(() -> checkForUpdate(true)).start();
            else getPreferences(MODE_PRIVATE).edit().putBoolean("autoUpdate", !auto).apply();
        }).show();
    }

    private void chooseCategory() {
        String[] names = getResources().getStringArray(R.array.searches);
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
