// Copyright (c) 2026 WSO2 LLC. (http://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import ballerina/lang.runtime;
import ballerina/test;

isolated int sharedServiceRuns = 0;
isolated int sharedJobRuns = 0;

isolated function getSharedServiceRuns() returns int {
    lock {
        return sharedServiceRuns;
    }
}

isolated function getSharedJobRuns() returns int {
    lock {
        return sharedJobRuns;
    }
}

Service sharedSchedulerService = service object {
    isolated function execute() {
        lock {
            sharedServiceRuns += 1;
        }
    }
};

isolated class SharedSchedulerJob {
    *Job;

    public isolated function execute() {
        lock {
            sharedJobRuns += 1;
        }
    }
}

// Jobs left running by other tests would keep the scheduler alive and hide the issue.
isolated function unscheduleAllJobs() returns error? {
    foreach JobId id in getRunningJobs() {
        check unscheduleJob(id);
    }
}

@test:Config {
    groups: ["listener", "sharedScheduler"]
}
function testUnscheduleLastJobKeepsListenerRunning() returns error? {
    check unscheduleAllJobs();
    Listener sharedListener = check new (trigger = {interval: 1});
    check sharedListener.attach(sharedSchedulerService, "shared-scheduler-service-1");
    check sharedListener.'start();
    JobId id = check scheduleJobRecurByFrequency(new SharedSchedulerJob(), 1);
    runtime:sleep(2);

    check unscheduleJob(id);
    int runsBefore = getSharedServiceRuns();
    runtime:sleep(4);
    int runsAfter = getSharedServiceRuns();
    test:assertTrue(runsAfter > runsBefore, "Listener service stopped after an unrelated job was unscheduled");
    check sharedListener.gracefulStop();
}

@test:Config {
    groups: ["listener", "sharedScheduler"]
}
function testStopLastListenerKeepsJobsRunning() returns error? {
    check unscheduleAllJobs();
    JobId id = check scheduleJobRecurByFrequency(new SharedSchedulerJob(), 1);
    Listener sharedListener = check new (trigger = {interval: 1});
    check sharedListener.attach(sharedSchedulerService, "shared-scheduler-service-2");
    check sharedListener.'start();
    runtime:sleep(2);

    check sharedListener.gracefulStop();
    int runsBefore = getSharedJobRuns();
    runtime:sleep(4);
    int runsAfter = getSharedJobRuns();
    test:assertTrue(runsAfter > runsBefore, "Job stopped after an unrelated listener was stopped");
    check unscheduleJob(id);
}
