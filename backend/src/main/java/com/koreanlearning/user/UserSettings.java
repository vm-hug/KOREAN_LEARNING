package com.koreanlearning.user;

public record UserSettings(int dailyNewLimit, int dailyMinutesGoal, String timezone, String locale,
                           boolean remindersEnabled) {}
