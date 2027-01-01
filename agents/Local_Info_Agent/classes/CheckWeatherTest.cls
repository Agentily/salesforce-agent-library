@isTest
private class CheckWeatherTest {
  @isTest
  static void returnsTemperatureRange() {
    CheckWeather.WeatherRequest req = new CheckWeather.WeatherRequest();
    req.dateToCheck = Date.today();
    CheckWeather.WeatherResponse res = CheckWeather.getWeather(
      new List<CheckWeather.WeatherRequest>{ req }
    )[0];
    Assert.areEqual(18.5, res.minTemperature, 'Sample minimum');
    Assert.areEqual(27.3, res.maxTemperature, 'Sample maximum');
    Assert.isTrue(
      res.temperatureDescription.contains(String.valueOf(res.minTemperature)),
      'The description should include the minimum temperature'
    );
  }

  @isTest
  static void shouldReturnOneResponsePerRequest_WhenCalledInBulk() {
    List<CheckWeather.WeatherRequest> requests = new List<CheckWeather.WeatherRequest>();
    for (Integer i = 0; i < 251; i++) {
      CheckWeather.WeatherRequest request = new CheckWeather.WeatherRequest();
      request.dateToCheck = Date.today().addDays(i);
      requests.add(request);
    }

    Test.startTest();
    List<CheckWeather.WeatherResponse> responses = CheckWeather.getWeather(
      requests
    );
    Test.stopTest();

    Assert.areEqual(251, responses.size(), 'One response per request');
  }
}
