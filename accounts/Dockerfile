# Bay 13's accounts service. .github/workflows/accounts.yml builds this, from the accounts folder.
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /from
COPY . .
RUN dotnet publish Accounts.csproj -c Release -o /accounts

FROM mcr.microsoft.com/dotnet/aspnet:10.0
COPY --from=build /accounts /accounts
# It keeps nothing here: that's all in the database
USER $APP_UID
EXPOSE 8080
ENTRYPOINT ["dotnet", "/accounts/Accounts.dll"]
