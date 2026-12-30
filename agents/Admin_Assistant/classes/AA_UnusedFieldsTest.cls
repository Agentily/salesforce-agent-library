@IsTest
private class AA_UnusedFieldsTest {
  private static AA_UnusedFields.Result run(String obj) {
    AA_UnusedFields.Request r = new AA_UnusedFields.Request();
    r.objectName = obj;
    return AA_UnusedFields.execute(new List<AA_UnusedFields.Request>{ r })[0];
  }

  @IsTest
  static void sortsFieldsByHowOftenTheyAreFilled() {
    List<Contact> people = new List<Contact>();
    for (Integer i = 0; i < 40; i++) {
      people.add(new Contact(LastName = 'Sample ' + i, Title = 'Tester'));
    }
    people[0].Department = 'One';
    insert people;
    // Standard fields stand in for custom ones, so the test needs no extra metadata.
    String text = AA_UnusedFields.report(
      Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
      new List<Schema.DescribeFieldResult>{
        Contact.Title.getDescribe(),
        Contact.Department.getDescribe(),
        Contact.AssistantName.getDescribe(),
        Contact.Description.getDescribe()
      }
    );
    Assert.isTrue(text.contains('all 40 records'), text);
    String empty = text.substringBetween('No values found:', 'Filled in under');
    Assert.isTrue(empty.contains('(AssistantName)'), text);
    Assert.isFalse(empty.contains('(Department)'), text);
    Assert.isTrue(text.contains('(Department): 1 of 40'), text);
    Assert.isFalse(text.contains('(Title)'), text);
    Assert.isTrue(
      text.substringAfter('Not checked').contains('Description'),
      text
    );
    Assert.isTrue(text.contains('not proof'), text);
  }

  @IsTest
  static void emptyObjectGivesNoVerdict() {
    String text = AA_UnusedFields.report(
      Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED),
      new List<Schema.DescribeFieldResult>{ Contact.Title.getDescribe() }
    );
    Assert.isTrue(text.contains('no way to tell'), text);
    Assert.isFalse(text.contains('No values found'), text);
  }

  @IsTest
  static void runsOnARealObject() {
    AA_UnusedFields.Result res = run('Contacts');
    Assert.isTrue(res.isSuccess, '' + res.errorMessage);
    Assert.isTrue(res.fieldSummary.contains('(Contact)'), res.fieldSummary);
  }

  @IsTest
  static void badInputIsExplained() {
    Assert.isTrue(run('').errorMessage.contains('which object'));
    Assert.isTrue(run('NoSuchObj').errorMessage.contains('No object found'));
  }
}
