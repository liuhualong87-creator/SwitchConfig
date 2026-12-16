package com.switchconfig.android

import android.app.Application

class SwitchConfigApp : Application() {
    lateinit var settingsStore: SettingsStore
        private set
    lateinit var database: SwitchDatabase
        private set
    lateinit var repo: Repo
        private set
    lateinit var ble: BleNus
        private set
    lateinit var session: ConsoleSession
        private set

    override fun onCreate() {
        super.onCreate()
        settingsStore = SettingsStore(this)
        database = SwitchDatabase.get(this)
        repo = Repo(database)
        ble = BleNus(this)
        session = ConsoleSession(ble, settingsStore)
    }
}
