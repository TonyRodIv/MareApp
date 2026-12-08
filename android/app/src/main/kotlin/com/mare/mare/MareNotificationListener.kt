package com.mare.mare

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt

data class StoredSuggestionResult(
    val id: String,
    val expense: ParsedBankExpense,
)

object BankSuggestionStore {
    const val KEY_ENABLED = "bank_notif_enabled"
    const val KEY_LIVE_ENABLED = "bank_live_notif_enabled"
    const val KEY_PENDING = "bank_pending_suggestions"
    const val KEY_APPROVED = "bank_approved_suggestions"
    const val ACTION_SAVE = "com.mare.mare.BANK_SUGGESTION_SAVE"
    const val ACTION_IGNORE = "com.mare.mare.BANK_SUGGESTION_IGNORE"
    const val ACTION_OPEN_SUGGESTIONS = "com.mare.mare.OPEN_BANK_SUGGESTIONS"
    const val ACTION_CHANGED = "com.mare.mare.BANK_SUGGESTION_CHANGED"
    const val EXTRA_ID = "suggestion_id"
    const val EXTRA_NOTIF_ID = "notif_id"
    const val CHANNEL_ID = "mare_bank_suggestions"
    const val LIVE_CHANNEL_ID = "mare_bank_live_suggestions"

    private val legacyBadNames = setOf(
        "credito aprovada",
        "crédito aprovada",
        "credito aprovado",
        "crédito aprovado",
        "debito aprovada",
        "débito aprovada",
        "debito aprovado",
        "débito aprovado",
        "no credito",
        "no crédito",
        "no debito",
        "no débito",
    )

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_ENABLED, false)

    fun setEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ENABLED, enabled).apply()
    }

    fun isLiveEnabled(context: Context): Boolean =
        context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
            .getBoolean(KEY_LIVE_ENABLED, false)

    fun setLiveEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_LIVE_ENABLED, enabled).apply()
    }

    fun addPending(context: Context, parsed: ParsedBankExpense): StoredSuggestionResult {
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val arr = readArray(prefs.getString(KEY_PENDING, null))
        val now = System.currentTimeMillis()

        // Deduplica alertas quase simultâneos (ex.: Google Wallet + app do banco para a mesma compra em até 45s)
        var mergedId: String? = null
        var mergedExpense = parsed
        val next = JSONArray()

        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val existingCents = item.optInt("cents", 0)
            val existingTs = item.optLong("timestamp", 0L)
            if (mergedId == null && existingCents == parsed.cents && abs(now - existingTs) <= 90_000L) {
                val id = item.optString("id").ifEmpty { UUID.randomUUID().toString() }
                mergedId = id
                val existingName = item.optString("name", "Compra")
                val existingDetected = item.optBoolean("nameDetected", existingName != "Compra") &&
                    existingName.lowercase(Locale.ROOT) !in legacyBadNames
                val chosenDetected = existingDetected || parsed.nameDetected
                val incomingIsWallet = BankNotificationParser.isWalletPackage(parsed.packageName)
                val chosenName = when {
                    parsed.nameDetected && !existingDetected -> parsed.name
                    !parsed.nameDetected && existingDetected -> existingName
                    // Carteiras NFC costumam trazer o nome limpo da maquininha, mas se o banco resolveu
                    // uma marca conhecida ou trouxe nome limpo sem asteriscos, ambos funcionam bem.
                    incomingIsWallet && parsed.nameDetected && !parsed.name.contains('*') -> parsed.name
                    !incomingIsWallet && parsed.nameDetected -> parsed.name
                    existingName.isNotBlank() -> existingName
                    else -> parsed.name
                }
                val existingBank = item.optString("bankName")
                val chosenBank = if (parsed.bankName != "Carteira" && parsed.bankName.isNotBlank()) {
                    parsed.bankName
                } else {
                    existingBank.ifBlank { parsed.bankName }
                }
                val chosenLast4 = parsed.cardLast4.ifEmpty { item.optString("cardLast4") }
                val existingMethod = item.optString("paymentMethod")
                val chosenMethod = when {
                    parsed.paymentMethod.isNotEmpty() && parsed.paymentMethod != "Aproximação" -> parsed.paymentMethod
                    existingMethod.isNotEmpty() && existingMethod != "Aproximação" -> existingMethod
                    else -> parsed.paymentMethod.ifEmpty { existingMethod }
                }
                val chosenInstallments = maxOf(parsed.installments, item.optInt("installments", 1))
                val existingRaw = item.optString("rawText")
                val chosenRaw = if (parsed.rawText.length >= existingRaw.length) parsed.rawText else existingRaw

                mergedExpense = ParsedBankExpense(
                    name = chosenName,
                    nameDetected = chosenDetected,
                    cents = parsed.cents,
                    installments = chosenInstallments,
                    cardLast4 = chosenLast4,
                    paymentMethod = chosenMethod,
                    bankName = chosenBank,
                    packageName = parsed.packageName,
                    rawText = chosenRaw,
                )
                next.put(toJson(id, mergedExpense, existingTs))
            } else {
                next.put(item)
            }
        }

        if (mergedId != null) {
            prefs.edit().putString(KEY_PENDING, next.toString()).apply()
            notifyChanged(context)
            return StoredSuggestionResult(mergedId, mergedExpense)
        }

        val id = UUID.randomUUID().toString()
        val fresh = JSONArray()
        fresh.put(toJson(id, parsed, now))
        for (i in 0 until minOf(arr.length(), 29)) {
            fresh.put(arr.getJSONObject(i))
        }
        prefs.edit().putString(KEY_PENDING, fresh.toString()).apply()
        notifyChanged(context)
        return StoredSuggestionResult(id, parsed)
    }

    private fun toJson(id: String, parsed: ParsedBankExpense, timestamp: Long): JSONObject =
        JSONObject().apply {
            put("id", id)
            put("name", parsed.name)
            put("nameDetected", parsed.nameDetected)
            put("cents", parsed.cents)
            put("installments", parsed.installments)
            put("cardLast4", parsed.cardLast4)
            put("paymentMethod", parsed.paymentMethod)
            put("bankName", parsed.bankName)
            put("packageName", parsed.packageName)
            put("rawText", parsed.rawText)
            put("timestamp", timestamp)
        }

    fun getPendingList(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val arr = readArray(prefs.getString(KEY_PENDING, null))
        return toList(arr)
    }

    fun approveById(context: Context, id: String) {
        cancelSystemNotification(context, id)
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val pending = readArray(prefs.getString(KEY_PENDING, null))
        val approved = readArray(prefs.getString(KEY_APPROVED, null))
        val nextPending = JSONArray()
        for (i in 0 until pending.length()) {
            val item = pending.getJSONObject(i)
            if (item.optString("id") == id) {
                approved.put(item)
            } else {
                nextPending.put(item)
            }
        }
        prefs.edit()
            .putString(KEY_PENDING, nextPending.toString())
            .putString(KEY_APPROVED, approved.toString())
            .apply()
        notifyChanged(context)
    }

    fun dismissById(context: Context, id: String) {
        cancelSystemNotification(context, id)
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val pending = readArray(prefs.getString(KEY_PENDING, null))
        val nextPending = JSONArray()
        for (i in 0 until pending.length()) {
            val item = pending.getJSONObject(i)
            if (item.optString("id") != id) {
                nextPending.put(item)
            }
        }
        prefs.edit().putString(KEY_PENDING, nextPending.toString()).apply()
        notifyChanged(context)
    }

    fun clearAllPending(context: Context) {
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val pending = readArray(prefs.getString(KEY_PENDING, null))
        for (i in 0 until pending.length()) {
            val id = pending.optJSONObject(i)?.optString("id").orEmpty()
            if (id.isNotEmpty()) cancelSystemNotification(context, id)
        }
        prefs.edit().remove(KEY_PENDING).apply()
        notifyChanged(context)
    }

    private fun cancelSystemNotification(context: Context, id: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(id.hashCode())
    }

    fun consumeApproved(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(MareWidgetStore.PREFS, Context.MODE_PRIVATE)
        val arr = readArray(prefs.getString(KEY_APPROVED, null))
        if (arr.length() == 0) return emptyList()
        prefs.edit().remove(KEY_APPROVED).apply()
        return toList(arr)
    }

    private fun notifyChanged(context: Context) {
        context.sendBroadcast(Intent(ACTION_CHANGED).setPackage(context.packageName))
    }

    private fun readArray(raw: String?): JSONArray {
        if (raw.isNullOrBlank()) return JSONArray()
        return try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    private fun toList(arr: JSONArray): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val rawName = o.optString("name").trim()
            val bank = o.optString("bankName")
            val isLegacyBad = rawName.isEmpty() ||
                rawName.lowercase(Locale.ROOT) in legacyBadNames ||
                rawName == "Gasto $bank"
            val cleanName = if (isLegacyBad) "Compra" else rawName
            val detected = if (isLegacyBad) {
                false
            } else if (o.has("nameDetected")) {
                o.optBoolean("nameDetected", cleanName != "Compra")
            } else {
                cleanName != "Compra"
            }
            out.add(
                mapOf(
                    "id" to o.optString("id"),
                    "name" to cleanName,
                    "nameDetected" to detected,
                    "cents" to o.optInt("cents"),
                    "installments" to o.optInt("installments", 1).coerceAtLeast(1),
                    "cardLast4" to o.optString("cardLast4"),
                    "paymentMethod" to o.optString("paymentMethod"),
                    "bankName" to bank,
                    "rawText" to o.optString("rawText"),
                    "timestamp" to o.optLong("timestamp"),
                )
            )
        }
        return out
    }
}

class MareNotificationListener : NotificationListenerService() {
    private var lastSignature = ""
    private var lastTimeMs = 0L

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        if (!BankSuggestionStore.isEnabled(this)) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        if (!BankNotificationParser.isSupportedBank(pkg)) return

        val n = sbn.notification ?: return
        if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return

        val extras = n.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val text = (bigText ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()).orEmpty()

        val sig = "$pkg|$title|$text"
        val now = System.currentTimeMillis()
        if (sig == lastSignature && (now - lastTimeMs) < 10_000L) return
        lastSignature = sig
        lastTimeMs = now

        val parsed = BankNotificationParser.parse(pkg, title, text) ?: return
        val stored = BankSuggestionStore.addPending(this, parsed)
        showSuggestionNotification(stored.id, stored.expense)
    }

    private fun showSuggestionNotification(id: String, parsed: ParsedBankExpense) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val liveMode = BankSuggestionStore.isLiveEnabled(this)
        val channelId = if (liveMode) BankSuggestionStore.LIVE_CHANNEL_ID else BankSuggestionStore.CHANNEL_ID

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                if (liveMode) "Gastos ao vivo (Now Bar)" else "Sugestões de gastos",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = if (liveMode) {
                    "Exibe gastos recém-detectados como atividade em andamento / Now Bar"
                } else {
                    "Sugestão rápida ao detectar compras em notificações de bancos"
                }
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(channel)
        }

        val notifId = id.hashCode()
        val fmt = NumberFormat.getCurrencyInstance(Locale("pt", "BR"))
        val money = fmt.format(parsed.cents / 100.0)
        val cardTag = if (parsed.cardLast4.isNotEmpty()) " ••${parsed.cardLast4}" else ""
        val methodTag = if (parsed.paymentMethod.isNotEmpty()) " · ${parsed.paymentMethod}" else ""

        val titleText = if (!parsed.nameDetected) {
            "Compra detectada · ${parsed.bankName}$cardTag"
        } else {
            "${parsed.name} · $money"
        }

        val bodyText = when {
            parsed.installments > 1 -> {
                val per = fmt.format((parsed.cents.toDouble() / parsed.installments) / 100.0)
                "${parsed.bankName}$cardTag · ${parsed.installments}x de $per ($money)"
            }
            !parsed.nameDetected -> {
                "$money$methodTag · Toque para dar nome ou salvar como Compra"
            }
            else -> {
                "${parsed.bankName}$cardTag$methodTag · Toque para revisar ou parcelar"
            }
        }

        val saveIntent = Intent(this, MareNotificationActionReceiver::class.java).apply {
            action = BankSuggestionStore.ACTION_SAVE
            putExtra(BankSuggestionStore.EXTRA_ID, id)
            putExtra(BankSuggestionStore.EXTRA_NOTIF_ID, notifId)
        }
        val savePi = PendingIntent.getBroadcast(
            this,
            notifId * 3 + 1,
            saveIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val ignoreIntent = Intent(this, MareNotificationActionReceiver::class.java).apply {
            action = BankSuggestionStore.ACTION_IGNORE
            putExtra(BankSuggestionStore.EXTRA_ID, id)
            putExtra(BankSuggestionStore.EXTRA_NOTIF_ID, notifId)
        }
        val ignorePi = PendingIntent.getBroadcast(
            this,
            notifId * 3 + 2,
            ignoreIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val openIntent = Intent(this, MainActivity::class.java).apply {
            action = BankSuggestionStore.ACTION_OPEN_SUGGESTIONS
            putExtra(BankSuggestionStore.EXTRA_ID, id)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openPi = PendingIntent.getActivity(
            this,
            notifId * 3 + 3,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            .setSmallIcon(R.drawable.ic_stat_wallet)
            .setContentTitle(titleText)
            .setContentText(bodyText)
            .setStyle(Notification.BigTextStyle().bigText(bodyText))
            .setContentIntent(openPi)
            .setDeleteIntent(ignorePi)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .addAction(Notification.Action.Builder(null, "Salvar", savePi).build())
            .addAction(
                Notification.Action.Builder(
                    null,
                    if (!parsed.nameDetected) "Dar nome" else "Editar",
                    openPi,
                ).build()
            )
            .addAction(Notification.Action.Builder(null, "Ignorar", ignorePi).build())

        if (liveMode) {
            // Android 16 Live Updates / Samsung One UI Now Bar (Promoted Ongoing Notification)
            val compactMoney = money.replace("\u00A0", "").replace(" ", "")
            val shortChip = if (compactMoney.length <= 8) {
                compactMoney
            } else {
                "R$${(parsed.cents / 100.0).roundToInt()}"
            }
            builder
                .setOngoing(true)
                .setAutoCancel(false)
                .setGroupSummary(false)
                .setColorized(false)
                .setCategory(Notification.CATEGORY_STATUS)
                .addExtras(
                    Bundle().apply {
                        putBoolean("android.requestPromotedOngoing", true)
                        putString("android.shortCriticalText", shortChip)
                    }
                )
            if (Build.VERSION.SDK_INT >= 36) {
                try {
                    val req = Notification.Builder::class.java.getMethod(
                        "setRequestPromotedOngoing",
                        Boolean::class.javaPrimitiveType,
                    )
                    req.invoke(builder, true)
                } catch (_: Exception) {
                }
                try {
                    val m = Notification.Builder::class.java.getMethod(
                        "setShortCriticalText",
                        CharSequence::class.java,
                    )
                    m.invoke(builder, shortChip)
                } catch (_: Exception) {
                }
            }
        } else {
            builder.setAutoCancel(true)
        }

        try {
            nm.notify(notifId, builder.build())
        } catch (_: SecurityException) {
        }
    }
}

class MareNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent == null) return
        val id = intent.getStringExtra(BankSuggestionStore.EXTRA_ID) ?: return
        val notifId = intent.getIntExtra(BankSuggestionStore.EXTRA_NOTIF_ID, 0)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (notifId != 0) nm?.cancel(notifId)

        when (intent.action) {
            BankSuggestionStore.ACTION_SAVE -> BankSuggestionStore.approveById(context, id)
            BankSuggestionStore.ACTION_IGNORE -> BankSuggestionStore.dismissById(context, id)
        }
    }
}
