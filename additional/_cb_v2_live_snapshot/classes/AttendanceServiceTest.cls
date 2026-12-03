@IsTest
static void lowAttendanceWarnsButAllowsRegularExam() {
    fourClasses();

    // Ben misses two of four classes.
    for (Attendance_Record__c a : [
        SELECT Id
        FROM Attendance_Record__c
        WHERE Registration__c = :reg('Absent')
        LIMIT 2
    ]) {
        AttendanceService.markStatus(
            a.Id,
            'Absent',
            'Not in class'
        );
    }

    System.assertEquals(
        50,
        AttendanceService.percentFor(reg('Absent'))
    );

    // Create a regular exam with sufficient capacity.
    Course_Offering__c off = [
        SELECT Course__c, Term__c
        FROM Course_Offering__c
        LIMIT 1
    ];

    Exam_Sitting__c sit = new Exam_Sitting__c(
        Capacity__c = 10,
        Course__c = off.Course__c,
        Term__c = off.Term__c,
        Starts_At__c = System.now().addDays(5),
        Ends_At__c = System.now().addDays(5).addHours(3),
        Status__c = 'Open',
        Exam_Type__c = 'Regular',
        Raw_Max__c = 100
    );
    insert sit;

    // Both students must be eligible.
    String lowAttendanceBooking =
        ExamService.book(reg('Absent'), sit.Id);

    String goodAttendanceBooking =
        ExamService.book(reg('Present'), sit.Id);

    System.assert(
        lowAttendanceBooking.startsWith('Booked. Hall ticket'),
        lowAttendanceBooking
    );

    System.assert(
        goodAttendanceBooking.startsWith('Booked. Hall ticket'),
        goodAttendanceBooking
    );

    System.assertEquals(
        2,
        [SELECT COUNT()
         FROM Exam_Registration__c
         WHERE Sitting__c = :sit.Id
         AND Status__c = 'Registered']
    );
}