package uz.shs.better_player_plus

import android.net.Uri
import android.content.Context
import android.util.Log
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cronet.CronetDataSource
import com.google.android.gms.net.CronetProviderInstaller
import com.google.android.gms.net.PlayServicesCronetProvider
import org.chromium.net.CronetEngine
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

@UnstableApi
internal object DataSourceUtils {
    private val initializing = AtomicBoolean(false)
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "BetterPlayer-Cronet").apply { isDaemon = true }
    }
    @Volatile private var engine: CronetEngine? = null

    /** Process-wide connection pool. Installation never delays player creation. */
    fun initialize(context: Context) {
        if (!initializing.compareAndSet(false, true)) return
        val applicationContext = context.applicationContext
        try {
            CronetProviderInstaller.installProvider(applicationContext)
                .addOnSuccessListener(executor) {
                    try {
                        engine = PlayServicesCronetProvider(applicationContext).createBuilder()
                            .enableHttp2(true)
                            .enableQuic(true)
                            .enableHttpCache(CronetEngine.Builder.HTTP_CACHE_DISABLED, 0)
                            .build()
                    } catch (_: RuntimeException) {
                        Log.i("BetterPlayer", "Cronet unavailable; using platform HTTP")
                    } catch (_: LinkageError) {
                        Log.i("BetterPlayer", "Cronet unavailable; using platform HTTP")
                    }
                }
                .addOnFailureListener(executor) {
                    Log.i("BetterPlayer", "Cronet provider unavailable; using platform HTTP")
                }
        } catch (_: RuntimeException) {
            Log.i("BetterPlayer", "Cronet provider unavailable; using platform HTTP")
        } catch (_: LinkageError) {
            Log.i("BetterPlayer", "Cronet provider unavailable; using platform HTTP")
        }
    }
    private const val USER_AGENT = "User-Agent"
    private const val USER_AGENT_PROPERTY = "http.agent"

    @JvmStatic
    fun getUserAgent(headers: Map<String, String>?): String? {
        return headers?.entries?.firstOrNull { it.key.equals(USER_AGENT, ignoreCase = true) }?.value
            ?: System.getProperty(USER_AGENT_PROPERTY)
    }

    private const val READ_TIMEOUT_MS = 12_000

    /**
     * An app-local relay answers once it has the whole segment from its own
     * upstream, which it gives up on after 30 seconds. Timing out sooner turns
     * a slow segment the relay is still fetching into retries and, after a
     * few, a failed stream; waiting it out costs only a rebuffer.
     */
    internal const val LOOPBACK_READ_TIMEOUT_MS = 40_000

    internal fun readTimeoutMsFor(uri: Uri?): Int {
        val host = uri?.host?.lowercase() ?: return READ_TIMEOUT_MS
        val loopback = host == "localhost" ||
            Regex("""^127\.\d{1,3}\.\d{1,3}\.\d{1,3}$""").matches(host)
        return if (loopback) LOOPBACK_READ_TIMEOUT_MS else READ_TIMEOUT_MS
    }

    @JvmStatic
    fun getDataSourceFactory(
        userAgent: String?,
        headers: Map<String, String>?,
        uri: Uri? = null
    ): DataSource.Factory {
        val requestHeaders = headers?.toMap() ?: emptyMap()
        val readTimeoutMs = readTimeoutMsFor(uri)
        val fallback = DefaultHttpDataSource.Factory()
            .setUserAgent(userAgent)
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(8_000)
            .setReadTimeoutMs(readTimeoutMs)
            .setDefaultRequestProperties(requestHeaders)
        return DataSource.Factory {
            // Late selection allows a source created during provider installation
            // to use Cronet for subsequent chunks. Never change a request in flight.
            val readyEngine = engine
            if (readyEngine == null) {
                fallback.createDataSource()
            } else {
                CronetDataSource.Factory(readyEngine, executor)
                    .setUserAgent(userAgent)
                    .setDefaultRequestProperties(requestHeaders)
                    .setConnectionTimeoutMs(8_000)
                    .setReadTimeoutMs(readTimeoutMs)
                    .setResetTimeoutOnRedirects(false)
                    .setHandleSetCookieRequests(true)
                    .createDataSource()
            }
        }
    }

    @JvmStatic
    fun isHTTP(uri: Uri?): Boolean {
        if (uri == null || uri.scheme == null) {
            return false
        }
        val scheme = uri.scheme
        return scheme == "http" || scheme == "https"
    }
}
