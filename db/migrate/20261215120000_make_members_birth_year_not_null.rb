# Every member must have a birth year, and the model has required one since birthdates were replaced with birth years.
# Production has no member without one, so this only lets the database enforce what the model already does. It is safe
# with the deployed code, which never writes a null birth year. Rolling back allows nulls again.
class MakeMembersBirthYearNotNull < ActiveRecord::Migration[8.1]
  def change
    change_column_null :members, :birth_year, false
  end
end
