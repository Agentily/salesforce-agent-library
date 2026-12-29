@isTest
private class CheckWeatherTest {
  @isTest
  static void returnsTemperatureRange() {
    CheckWeather.WeatherRequest req = new CheckWeather.WeatherRequest();
    req.dateToCheck = Date.today();
    CheckWeather.WeatherResponse res = CheckWeather.getWeather(
      new List<CheckWeather.WeatherRequest>{ req }
    )[0];
    Assert.isTrue(res.minTemperature < res.maxTemperature);
    Assert.isTrue(
      res.temperatureDescription.contains(String.valueOf(res.minTemperature))
    );
  }
}
