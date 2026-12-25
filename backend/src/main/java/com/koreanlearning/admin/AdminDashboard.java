package com.koreanlearning.admin;

import com.koreanlearning.common.Page;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

record AdminDashboard(String timezone, LocalDate from, LocalDate to, Overview overview,
                      List<Day> days, Page<Learner> ranking) {
    record Overview(long activeLearners, long learnersMeetingGoal, long activeLearnerDays,
                    long goalLearnerDays, long studySeconds, long reviews, long submissions) {}

    record Day(LocalDate date, long activeLearners, long learnersMeetingGoal, long studySeconds,
               long reviews, long submissions) {}

    record Learner(UUID id, String displayName, String email, int dailyMinutesGoal, long activeDays,
                   long goalDays, long studySeconds, long reviews, long submissions, LocalDate lastActiveOn) {}
}
