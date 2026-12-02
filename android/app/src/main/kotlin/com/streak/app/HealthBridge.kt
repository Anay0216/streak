package com.streak.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.health.connect.AggregateRecordsRequest
import android.health.connect.AggregateRecordsResponse
import android.health.connect.HealthConnectException
import android.health.connect.HealthConnectManager
import android.health.connect.HealthPermissions
import android.health.connect.ReadRecordsRequestUsingFilters
import android.health.connect.ReadRecordsResponse
import android.health.connect.TimeInstantRangeFilter
import android.health.connect.datatypes.ActiveCaloriesBurnedRecord
import android.health.connect.datatypes.ExerciseSessionRecord
import android.health.connect.datatypes.SleepSessionRecord
import android.health.connect.datatypes.StepsRecord
import android.health.connect.datatypes.WeightRecord
import android.health.connect.datatypes.units.Energy
import android.os.Build
import android.os.OutcomeReceiver
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodChannel
import java.time.Duration
import java.time.Instant
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

object HealthBridge {
    const val CHANNEL = "streak/health"
    const val OPENGYM_PACKAGE = "ch.duartesantos.opengym"
    private const val REQUEST_CODE = 4271
    private var pending: MethodChannel.Result? = null

    private val supported get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE

    fun attach(activity: Activity, channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isOpenGymInstalled" -> {
                    result.success(activity.packageManager.getLaunchIntentForPackage(OPENGYM_PACKAGE) != null)
                    return@setMethodCallHandler
                }
                "openOpenGym" -> {
                    val launch = activity.packageManager.getLaunchIntentForPackage(OPENGYM_PACKAGE)
                    if (launch != null) {
                        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        activity.startActivity(launch)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                    return@setMethodCallHandler
                }
            }

            if (!supported) {
                result.success(if (call.method == "status") "unsupported" else null)
                return@setMethodCallHandler
            }

            val metric = call.argument<String>("metric") ?: "steps"
            when (call.method) {
                "status" -> result.success(status(activity, metric))
                "request" -> request(activity, metric, result)
                "openSettings" -> result.success(openSettings(activity))
                "readSteps" -> readSteps(activity, call.argument<List<List<Number>>>("ranges").orEmpty(), result)
                "readMetric" -> readMetric(
                    activity,
                    metric,
                    call.argument<List<List<Number>>>("ranges").orEmpty(),
                    result,
                )
                else -> result.notImplemented()
            }
        }
    }

    fun onPermissionResult(requestCode: Int, results: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        result.success(results.isNotEmpty() && results.all { it == PackageManager.PERMISSION_GRANTED })
        return true
    }

    fun isUsageIntent(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_VIEW_PERMISSION_USAGE) return false
        intent.action = Intent.ACTION_MAIN
        return true
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun permissionsFor(metric: String): Array<String> = when (metric) {
        "steps" -> arrayOf(HealthPermissions.READ_STEPS)
        "workouts", "workoutMinutes", "openGymWorkouts", "openGymMinutes" -> arrayOf(HealthPermissions.READ_EXERCISE)
        "activeCalories" -> arrayOf(HealthPermissions.READ_ACTIVE_CALORIES_BURNED)
        "sleepMinutes" -> arrayOf(HealthPermissions.READ_SLEEP)
        "weight" -> arrayOf(HealthPermissions.READ_WEIGHT)
        "all" -> arrayOf(
            HealthPermissions.READ_STEPS,
            HealthPermissions.READ_EXERCISE,
            HealthPermissions.READ_ACTIVE_CALORIES_BURNED,
            HealthPermissions.READ_SLEEP,
            HealthPermissions.READ_WEIGHT,
        )
        else -> arrayOf(HealthPermissions.READ_STEPS)
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun status(activity: Activity, metric: String = "steps"): String {
        if (activity.getSystemService(HealthConnectManager::class.java) == null) return "unsupported"
        val perms = permissionsFor(metric)
        val granted = perms.all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        return if (granted) "granted" else "denied"
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun request(activity: Activity, metric: String, result: MethodChannel.Result) {
        if (status(activity, metric) == "granted") return result.success(true)
        pending?.success(false)
        pending = result
        try {
            activity.requestPermissions(permissionsFor(metric), REQUEST_CODE)
        } catch (e: Exception) {
            pending = null
            result.success(false)
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun openSettings(activity: Activity): Boolean = try {
        activity.startActivity(
            Intent(HealthConnectManager.ACTION_MANAGE_HEALTH_PERMISSIONS)
                .putExtra(Intent.EXTRA_PACKAGE_NAME, activity.packageName),
        )
        true
    } catch (e: Exception) {
        false
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readSteps(activity: Activity, ranges: List<List<Number>>, result: MethodChannel.Result) {
        val manager = activity.getSystemService(HealthConnectManager::class.java)
        if (manager == null || ranges.isEmpty() || status(activity, "steps") != "granted") {
            return result.success(null)
        }
        val counts = LongArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else counts.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val request = AggregateRecordsRequest.Builder<Long>(filter)
                .addAggregationType(StepsRecord.STEPS_COUNT_TOTAL)
                .build()
            try {
                manager.aggregate(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<AggregateRecordsResponse<Long>, HealthConnectException> {
                        override fun onResult(response: AggregateRecordsResponse<Long>) {
                            counts[i] = response.get(StepsRecord.STEPS_COUNT_TOTAL) ?: 0L
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readMetric(
        activity: Activity,
        metric: String,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
    ) {
        val manager = activity.getSystemService(HealthConnectManager::class.java)
        if (manager == null || ranges.isEmpty() || status(activity, metric) != "granted") {
            return result.success(null)
        }
        when (metric) {
            "steps" -> readAggregateDouble(activity, manager, ranges, result) { filter ->
                AggregateRecordsRequest.Builder<Long>(filter)
                    .addAggregationType(StepsRecord.STEPS_COUNT_TOTAL)
                    .build() to { resp: AggregateRecordsResponse<*> ->
                    (resp.get(StepsRecord.STEPS_COUNT_TOTAL) ?: 0L).toDouble()
                }
            }
            "activeCalories" -> readCalories(activity, manager, ranges, result)
            "workouts", "workoutMinutes", "openGymWorkouts", "openGymMinutes" ->
                readExercises(activity, manager, metric, ranges, result)
            "sleepMinutes" -> readSleep(activity, manager, ranges, result)
            "weight" -> readWeight(activity, manager, ranges, result)
            else -> result.success(null)
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun <T : Any> readAggregateDouble(
        activity: Activity,
        manager: HealthConnectManager,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
        build: (TimeInstantRangeFilter) -> Pair<AggregateRecordsRequest<T>, (AggregateRecordsResponse<*>) -> Double>,
    ) {
        val values = DoubleArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else values.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val (request, extract) = build(filter)
            try {
                manager.aggregate(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<AggregateRecordsResponse<T>, HealthConnectException> {
                        override fun onResult(response: AggregateRecordsResponse<T>) {
                            values[i] = extract(response)
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readCalories(
        activity: Activity,
        manager: HealthConnectManager,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
    ) {
        val values = DoubleArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else values.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val request = AggregateRecordsRequest.Builder<Energy>(filter)
                .addAggregationType(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL)
                .build()
            try {
                manager.aggregate(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<AggregateRecordsResponse<Energy>, HealthConnectException> {
                        override fun onResult(response: AggregateRecordsResponse<Energy>) {
                            values[i] = response.get(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL)?.inKilocalories ?: 0.0
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun isOpenGymRecord(record: ExerciseSessionRecord): Boolean {
        val origin = record.metadata.dataOrigin.packageName
        val clientId = record.metadata.clientRecordId ?: ""
        return origin.startsWith(OPENGYM_PACKAGE) || clientId.startsWith("opengym-")
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readExercises(
        activity: Activity,
        manager: HealthConnectManager,
        metric: String,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
    ) {
        val values = DoubleArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        val onlyOpenGym = metric == "openGymWorkouts" || metric == "openGymMinutes"
        val wantMinutes = metric == "workoutMinutes" || metric == "openGymMinutes"
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else values.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val request = ReadRecordsRequestUsingFilters.Builder(ExerciseSessionRecord::class.java)
                .setTimeRangeFilter(filter)
                .build()
            try {
                manager.readRecords(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<ReadRecordsResponse<ExerciseSessionRecord>, HealthConnectException> {
                        override fun onResult(response: ReadRecordsResponse<ExerciseSessionRecord>) {
                            val records = response.records.filter { !onlyOpenGym || isOpenGymRecord(it) }
                            values[i] = if (wantMinutes) {
                                records.sumOf {
                                    val mins = Duration.between(it.startTime, it.endTime).toMinutes()
                                    if (mins > 0) mins.toDouble() else 0.0
                                }
                            } else {
                                records.size.toDouble()
                            }
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readSleep(
        activity: Activity,
        manager: HealthConnectManager,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
    ) {
        val values = DoubleArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else values.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val request = ReadRecordsRequestUsingFilters.Builder(SleepSessionRecord::class.java)
                .setTimeRangeFilter(filter)
                .build()
            try {
                manager.readRecords(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<ReadRecordsResponse<SleepSessionRecord>, HealthConnectException> {
                        override fun onResult(response: ReadRecordsResponse<SleepSessionRecord>) {
                            values[i] = response.records.sumOf {
                                val mins = Duration.between(it.startTime, it.endTime).toMinutes()
                                if (mins > 0) mins.toDouble() else 0.0
                            }
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun readWeight(
        activity: Activity,
        manager: HealthConnectManager,
        ranges: List<List<Number>>,
        result: MethodChannel.Result,
    ) {
        val values = DoubleArray(ranges.size)
        val left = AtomicInteger(ranges.size)
        val failed = AtomicBoolean(false)
        fun finish() {
            if (left.decrementAndGet() == 0) result.success(if (failed.get()) null else values.toList())
        }
        ranges.forEachIndexed { i, range ->
            val filter = TimeInstantRangeFilter.Builder()
                .setStartTime(Instant.ofEpochMilli(range[0].toLong()))
                .setEndTime(Instant.ofEpochMilli(range[1].toLong()))
                .build()
            val request = ReadRecordsRequestUsingFilters.Builder(WeightRecord::class.java)
                .setTimeRangeFilter(filter)
                .build()
            try {
                manager.readRecords(
                    request,
                    activity.mainExecutor,
                    object : OutcomeReceiver<ReadRecordsResponse<WeightRecord>, HealthConnectException> {
                        override fun onResult(response: ReadRecordsResponse<WeightRecord>) {
                            val latest = response.records.maxByOrNull { it.time }
                            values[i] = latest?.weight?.inKilograms ?: 0.0
                            finish()
                        }

                        override fun onError(error: HealthConnectException) {
                            failed.set(true)
                            finish()
                        }
                    },
                )
            } catch (e: Exception) {
                failed.set(true)
                finish()
            }
        }
    }
}
