desc "Sync listings from CIM"
task sync: :environment do
  result = ListingSyncService.new.sync
  puts "#{result.new_count} new, #{result.updated_count} updated, #{result.total_count} total"
end
