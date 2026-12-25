package com.example.together

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import java.net.HttpURLConnection
import java.net.URI
import kotlin.concurrent.thread
import org.json.JSONArray
import org.json.JSONObject

/**
 * Tells about news while the app is closed.
 *
 * Android wakes [NewsJob] a few times an hour. It asks the server one small
 * question and is done: Flutter is not started for it. What it asks with and the
 * words it shows were left here by the app, see `closed_app_news.dart`.
 */
object ClosedAppNews {
    const val CHECK_JOB = 7101
    const val REMINDER_JOB = 7102

    /** The extra that tells the app which part a notification belongs to. */
    const val OPEN = "together.open"

    private const val PERIOD = 15 * 60 * 1000L
    private const val PLAN = "plan"
    private const val REMINDED_UNTIL = "reminded_until"
    private const val THINKING = "thinking"
    private const val DATES = "dates"
    private const val NEWS = "news"

    private fun store(context: Context): SharedPreferences =
        context.getSharedPreferences("closed_app_news", Context.MODE_PRIVATE)

    private fun jobs(context: Context) = context.getSystemService(JobScheduler::class.java)

    private fun notifications(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    /** Follows a new plan, as JSON. */
    fun start(context: Context, plan: String) {
        val store = store(context)
        val edit = store.edit().putString(PLAN, plan)
        if (!store.contains(REMINDED_UNTIL)) {
            edit.putLong(REMINDED_UNTIL, System.currentTimeMillis())
        }
        edit.apply()
        val json = JSONObject(plan)
        createChannels(context, json.getJSONObject("channels"))
        if (json.isNull("check")) {
            jobs(context).cancel(CHECK_JOB)
        } else if (jobs(context).getPendingJob(CHECK_JOB) == null) {
            jobs(context).schedule(
                JobInfo.Builder(CHECK_JOB, ComponentName(context, NewsJob::class.java))
                    .setPeriodic(PERIOD)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build(),
            )
        }
        scheduleReminder(context, json)
    }

    /** Forgets everything: switched off, signed out or no pair any more. */
    fun stop(context: Context) {
        jobs(context).cancel(CHECK_JOB)
        jobs(context).cancel(REMINDER_JOB)
        store(context).edit().clear().apply()
        clear(context)
    }

    /** The app is open now, so what it told about can go. */
    fun clear(context: Context) {
        for (shown in notifications(context).activeNotifications) {
            if (shown.tag == NEWS || shown.tag == DATES) {
                notifications(context).cancel(shown.tag, shown.id)
            }
        }
    }

    /** Asks the server what is new. Runs in the background and may fail. */
    fun check(context: Context) {
        val plan = JSONObject(store(context).getString(PLAN, null) ?: return stop(context))
        val question = plan.optJSONObject("check") ?: return
        val answer = ask(question) ?: return
        if (answer == "null") {
            // The server doesn't know this phone any more.
            jobs(context).cancel(CHECK_JOB)
            return
        }
        val news = JSONArray(answer)
        val texts = plan.getJSONObject("texts")
        for (i in 0 until news.length()) {
            val kind = news.getJSONObject(i).getString("kind")
            val count = news.getJSONObject(i).getInt("count")
            val words = texts.optJSONObject(kind) ?: continue
            show(
                context,
                tag = NEWS,
                id = kind.hashCode(),
                channel = if (kind == THINKING) THINKING else NEWS,
                title = plan.getString("title"),
                text = words.getString(if (count == 1) "one" else "many").replace("{n}", "$count"),
                open = kind,
            )
        }
    }

    private fun ask(question: JSONObject): String? {
        val connection = URI.create(question.getString("url")).toURL().openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 15_000
            connection.readTimeout = 15_000
            connection.doOutput = true
            connection.setRequestProperty("apikey", question.getString("apikey"))
            connection.setRequestProperty("Content-Type", "application/json")
            val body = JSONObject().put("p_key", question.getString("key")).toString()
            connection.outputStream.use { it.write(body.toByteArray()) }
            if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
            return connection.inputStream.bufferedReader().use { it.readText() }.trim()
        } finally {
            connection.disconnect()
        }
    }

    /** Shows the dates whose moment has come, and waits for the next one. */
    fun remind(context: Context) {
        val store = store(context)
        val plan = JSONObject(store.getString(PLAN, null) ?: return)
        val now = System.currentTimeMillis()
        val since = store.getLong(REMINDED_UNTIL, now)
        val reminders = plan.getJSONArray("reminders")
        for (i in 0 until reminders.length()) {
            val reminder = reminders.getJSONObject(i)
            val at = reminder.getLong("at")
            // After "until" the words would be wrong: "tomorrow" is over.
            if (at > since && at <= now && now < reminder.getLong("until")) {
                show(
                    context,
                    tag = DATES,
                    id = reminder.getString("id").hashCode(),
                    channel = DATES,
                    title = reminder.getString("title"),
                    text = reminder.getString("text"),
                    open = "date",
                )
            }
        }
        store.edit().putLong(REMINDED_UNTIL, now).apply()
        scheduleReminder(context, plan)
    }

    private fun scheduleReminder(context: Context, plan: JSONObject) {
        val now = System.currentTimeMillis()
        val since = store(context).getLong(REMINDED_UNTIL, now)
        val reminders = plan.getJSONArray("reminders")
        val next = (0 until reminders.length())
            .map { reminders.getJSONObject(it) }
            .filter { it.getLong("at") > since && it.getLong("until") > now }
            .minOfOrNull { it.getLong("at") }
        if (next == null) {
            jobs(context).cancel(REMINDER_JOB)
            return
        }
        val wait = maxOf(0L, next - now)
        jobs(context).schedule(
            JobInfo.Builder(REMINDER_JOB, ComponentName(context, NewsJob::class.java))
                .setMinimumLatency(wait)
                .setOverrideDeadline(wait + PERIOD)
                .setPersisted(true)
                .build(),
        )
    }

    private fun createChannels(context: Context, names: JSONObject) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        for (id in listOf(NEWS, THINKING, DATES)) {
            val channel = NotificationChannel(
                id,
                names.getString(id),
                NotificationManager.IMPORTANCE_HIGH,
            )
            if (id == THINKING) {
                channel.enableVibration(true)
                channel.vibrationPattern = PhoneChannel.HEARTBEAT
            }
            notifications(context).createNotificationChannel(channel)
        }
    }

    private fun show(
        context: Context,
        tag: String,
        id: Int,
        channel: String,
        title: String,
        text: String,
        open: String,
    ) {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND)
                .setVibrate(if (channel == THINKING) PhoneChannel.HEARTBEAT else longArrayOf(0, 250))
        }
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(OPEN, open)
        val notification = builder
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFF8B78D6.toInt())
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context,
                    open.hashCode(),
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .build()
        notifications(context).notify(tag, id, notification)
    }
}

/** Android starts it when there is a network, or when a date has come. */
class NewsJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        val context = applicationContext
        if (params.jobId == ClosedAppNews.REMINDER_JOB) {
            attempt { ClosedAppNews.remind(context) }
            return false
        }
        thread(name = "together-news") {
            attempt { ClosedAppNews.check(context) }
            jobFinished(params, false)
        }
        return true
    }

    /** Cut short, for example because the network is gone. The next one is soon. */
    override fun onStopJob(params: JobParameters): Boolean = false

    private fun attempt(work: () -> Unit) {
        try {
            work()
        } catch (error: Exception) {
            // Only the type: the message can hold an address.
            Log.w("Together", "News: ${error.javaClass.simpleName}")
        }
    }
}
